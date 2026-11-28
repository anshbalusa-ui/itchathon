#!/usr/bin/env python3
"""Bounded IPC Toolkit CCD contact experiment; not a cloth or garment solver."""
import argparse
import datetime
import hashlib
import importlib.metadata
import json
import math
import pathlib
import sys
import time
import uuid

import jsonschema
import numpy as np
import rfc8785
from referencing import Registry, Resource
from referencing.exceptions import NoSuchResource


SOLVER = "ipc-toolkit-1.3.1"
MAX_INPUT_BYTES = 64 * 1024 * 1024
MAX_TOTAL_VERTICES = 300_000
MAX_TOTAL_TRIANGLES = 600_000
HEX = set("0123456789abcdef")
CONTRACTS = pathlib.Path(__file__).resolve().parents[2] / "Shared" / "Contracts"


def utc_now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")


def canonical_hash(value):
    return hashlib.sha256(rfc8785.dumps(value)).hexdigest()


def offline_schema():
    resources = []
    for path in CONTRACTS.glob("*.schema.json"):
        schema = json.loads(path.read_text(encoding="utf-8"))
        resource = Resource.from_contents(schema)
        resources.append((schema.get("$id", path.name), resource))
        resources.append(("https://schemas.onyou.studio/" + path.name, resource))

    def reject_remote(uri):
        raise NoSuchResource(ref=uri)

    registry = Registry(retrieve=reject_remote).with_resources(resources)
    schema_path = CONTRACTS / "simulation-input.schema.json"
    schema = json.loads(schema_path.read_text(encoding="utf-8"))
    return jsonschema.Draft7Validator(schema, registry=registry, format_checker=jsonschema.FormatChecker())


def validate_schema(data):
    validator = offline_schema()
    error = next(iter(validator.iter_errors(data)), None)
    if error is not None:
        location = ".".join(str(part) for part in error.absolute_path) or "<root>"
        raise ValueError(f"SimulationInput schema invalid at {location}: {error.message}")


def validate_mesh(vertices, triangles, label):
    points = np.asarray(vertices, dtype=np.float64)
    faces = np.asarray(triangles, dtype=np.int64)
    if points.ndim != 2 or points.shape[1] != 3 or len(points) < 3 or not np.isfinite(points).all():
        raise ValueError(label + " vertices are malformed or non-finite.")
    if faces.ndim != 2 or faces.shape[1] != 3 or len(faces) == 0 or faces.min() < 0 or faces.max() >= len(points):
        raise ValueError(label + " triangles are malformed or out of range.")
    if any(len(set(map(int, face))) != 3 for face in faces):
        raise ValueError(label + " contains a repeated-index triangle.")
    return points, faces


def validate_input(data):
    validate_schema(data)
    source = data["source"]
    if source["solver"] != SOLVER:
        raise ValueError("Input does not target pinned IPC Toolkit 1.3.1.")
    hashes = source["hashes"]
    panels, seams = data["panels"], data["seams"]
    vertices_count = sum(len(panel["vertices"]) for panel in panels) + len(data["reference"]["body"]["vertices"])
    triangle_count = sum(len(panel["triangles"]) for panel in panels) + len(data["reference"]["body"]["triangles"]) // 3
    if vertices_count > MAX_TOTAL_VERTICES or triangle_count > MAX_TOTAL_TRIANGLES:
        raise ValueError("Input exceeds the bounded total mesh resource limits.")
    if len({panel["pieceId"] for panel in panels}) != len(panels) or "front" not in {panel["pieceId"] for panel in panels}:
        raise ValueError("Expected one uniquely identified actual front panel among the five source panels.")
    for panel in panels:
        validate_mesh(panel["vertices"], panel["triangles"], "Panel " + panel["pieceId"])
    reference = data["reference"]
    if reference["modelId"] != source["modelId"]:
        raise ValueError("Reference model identity is missing or stale.")
    body = reference["body"]
    body_faces_raw = np.asarray(body["triangles"], dtype=np.int64)
    if body_faces_raw.size % 3:
        raise ValueError("Reference body triangle indices are not a multiple of three.")
    body_vertices, body_faces = validate_mesh(body["vertices"], body_faces_raw.reshape(-1, 3), "Reference body")
    calculated = {
        "specification": canonical_hash(data["specification"]),
        "pattern": canonical_hash(data["pattern"]),
        "size": canonical_hash(data["size"]),
        "material": canonical_hash(data["material"]),
        "model": canonical_hash({"modelRevision": reference["modelRevision"], "bodyAssetDescriptor": reference["bodyAssetDescriptor"], "body": body}),
        "mesh": canonical_hash({"panels": panels, "seams": seams}),
    }
    if any(hashes[key] != value for key, value in calculated.items()):
        raise ValueError("A recomputed source hash is stale.")
    blank_input = dict(data)
    blank_source = dict(source)
    blank_hashes = dict(hashes)
    blank_hashes["input"] = ""
    blank_source["hashes"] = blank_hashes
    blank_input["source"] = blank_source
    if canonical_hash(blank_input) != hashes["input"]:
        raise ValueError("Simulation input hash does not match its JCS canonical bytes.")
    return panels, body_vertices, body_faces


def _cross_partition(a, b, split):
    return (int(a) < split) != (int(b) < split)


def filter_panel_reference_candidates(candidates, mesh, split):
    """Filter native candidate vectors in Python, outside IPC/TBB kernels."""
    edges, faces = mesh.edges, mesh.faces
    def edge_vertices(edge_id):
        return edges[int(edge_id)]

    candidates.vv_candidates = [
        candidate for candidate in candidates.vv_candidates
        if _cross_partition(candidate.vertex0_id, candidate.vertex1_id, split)
    ]
    candidates.ev_candidates = [
        candidate for candidate in candidates.ev_candidates
        if any(_cross_partition(vertex, candidate.vertex_id, split)
               for vertex in edge_vertices(candidate.edge_id))
    ]
    candidates.ee_candidates = [
        candidate for candidate in candidates.ee_candidates
        if any(_cross_partition(a, b, split)
               for a in edge_vertices(candidate.edge0_id)
               for b in edge_vertices(candidate.edge1_id))
    ]
    candidates.fv_candidates = [
        candidate for candidate in candidates.fv_candidates
        if any(_cross_partition(vertex, candidate.vertex_id, split)
               for vertex in faces[int(candidate.face_id)])
    ]


def experiment(ipctk, panels, body_vertices, body_faces):
    # Default native candidate predicates avoid Python callbacks in TBB workers.
    thread_count = 1
    ipctk.set_num_threads(thread_count)
    panel = next(item for item in panels if item["pieceId"] == "front")
    p_vertices, p_faces = validate_mesh(panel["vertices"], panel["triangles"], "Selected front panel")
    body_min, body_max = body_vertices.min(axis=0), body_vertices.max(axis=0)
    p_center = (p_vertices.min(axis=0) + p_vertices.max(axis=0)) * 0.5
    torso_y = body_min[1] + (body_max[1] - body_min[1]) * 0.62
    initial = np.array([((body_min[0] + body_max[0]) * 0.5) - p_center[0],
                        torso_y - p_center[1], body_max[2] + 0.02], dtype=np.float64)
    target = initial.copy()
    target[2] = body_min[2] - 0.02
    minimum_separation = 0.001
    dynamic_start = p_vertices + initial
    dynamic_end = p_vertices + target
    start = np.vstack((dynamic_start, body_vertices))
    end = np.vstack((dynamic_end, body_vertices))
    faces = np.vstack((p_faces, body_faces + len(p_vertices))).astype(np.int32, copy=False)
    edges = np.asarray(ipctk.edges(faces), dtype=np.int32)
    mesh = ipctk.CollisionMesh(start, edges, faces)
    broad_phase = ipctk.BroadPhaseMethod.HASH_GRID
    tolerance = 1e-6
    max_iterations = 100_000
    conservative_rescaling = 0.8
    narrow_phase = ipctk.TightInclusionCCD(tolerance, max_iterations, conservative_rescaling)
    candidates = ipctk.Candidates()
    candidates.build(mesh, start, end, minimum_separation, broad_phase)
    filter_panel_reference_candidates(candidates, mesh, len(p_vertices))
    alpha = float(candidates.compute_collision_free_stepsize(mesh, start, end, minimum_separation, narrow_phase))
    if not math.isfinite(alpha) or alpha <= 0.0 or alpha >= 1.0:
        raise RuntimeError("IPC did not return a positive, conservative collision-free prefix before contact.")
    safe_end = start + (end - start) * alpha
    if not candidates.is_step_collision_free(mesh, start, safe_end, minimum_separation, narrow_phase):
        raise RuntimeError("IPC did not confirm its returned prefix is collision-free.")
    # Validate full sweep contact directly; conservative rescaling means a tiny
    # post-alpha interval is not a valid contact test.
    if candidates.is_step_collision_free(mesh, start, end, minimum_separation, narrow_phase):
        raise RuntimeError("IPC did not detect contact over the complete front-to-back sweep.")
    safe_vertices = dynamic_start + (dynamic_end - dynamic_start) * alpha
    if not np.isfinite(safe_vertices).all():
        raise RuntimeError("IPC safe-prefix geometry is non-finite.")
    panel_edges = np.asarray(ipctk.edges(p_faces), dtype=np.int64)
    rest_lengths = np.linalg.norm(p_vertices[panel_edges[:, 0]] - p_vertices[panel_edges[:, 1]], axis=1)
    result_lengths = np.linalg.norm(safe_vertices[panel_edges[:, 0]] - safe_vertices[panel_edges[:, 1]], axis=1)
    if not np.allclose(rest_lengths, result_lengths, rtol=1e-12, atol=1e-12):
        raise RuntimeError("Rigid contact sweep changed panel topology or rest-edge lengths.")
    output = {"pieceId": panel["pieceId"], "vertices": safe_vertices.tolist(), "triangles": panel["triangles"]}
    settings = {
        "experiment": "single-panel-linear-sweep-ccd-v1", "panelPieceId": panel["pieceId"],
        "initialClearanceM": 0.02, "targetClearanceM": 0.02, "minimumSeparationM": minimum_separation,
        "initialTranslation": initial.tolist(), "targetTranslation": target.tolist(),
        "dynamicVertexCount": len(p_vertices), "referenceVertexCount": len(body_vertices),
        "collisionFilter": "panel-reference-only-native-candidates", "broadPhase": "HASH_GRID",
        "narrowPhase": "TIGHT_INCLUSION", "tolerance": tolerance, "maxIterations": max_iterations,
        "threadCount": thread_count, "conservativeRescaling": conservative_rescaling,
        "collisionFreeStep": alpha,
        "resultConfiguration": "conservative-collision-free-prefix",
    }
    evidence = [
        f"IPC compute_collision_free_stepsize returned alpha={alpha:.17g}.",
        "IPC CCD confirmed the returned prefix collision-free and detected contact over the full sweep.",
        f"Actual front panel triangles: {len(p_faces)}; actual reference triangles: {len(body_faces)}.",
        "Topology and panel rest-edge lengths are unchanged by the rigid translation.",
        "Output is the conservative collision-free prefix in authored reference WORLD metres (right-handed, +Y up, +Z front).",
    ]
    return output, settings, evidence


def write_outputs(output_path, result, run):
    output_path.parent.mkdir(parents=True, exist_ok=True)
    run_path = output_path.with_name(output_path.stem + ".run.json")
    result_bytes = (json.dumps(result, indent=2, allow_nan=False) + "\n").encode("utf-8")
    run_bytes = (json.dumps(run, indent=2, allow_nan=False) + "\n").encode("utf-8")
    # Stage both files before replacing either destination.
    staged = []
    try:
        for path, content in ((output_path, result_bytes), (run_path, run_bytes)):
            temp = path.with_name(path.name + "." + uuid.uuid4().hex + ".tmp")
            temp.write_bytes(content)
            staged.append((temp, path))
        for temp, path in staged:
            temp.replace(path)
    finally:
        for temp, _ in staged:
            if temp.exists():
                temp.unlink()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True, type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    args = parser.parse_args()
    started = utc_now()
    start_clock = time.perf_counter()
    with args.input.open("rb") as input_file:
        input_bytes = input_file.read(MAX_INPUT_BYTES + 1)
    if len(input_bytes) > MAX_INPUT_BYTES:
        raise ValueError(f"Input exceeds the {MAX_INPUT_BYTES}-byte resource limit; outputs were left unchanged.")
    input_digest = hashlib.sha256(input_bytes).hexdigest()
    input_data = json.loads(
        input_bytes.decode("utf-8"),
        parse_constant=lambda value: (_ for _ in ()).throw(ValueError("Non-finite JSON value: " + value)),
    )
    # Everything through validate_input is admission: failures create no files
    # and cannot overwrite any previous result or run record.
    panels, body_vertices, body_faces = validate_input(input_data)
    source = input_data["source"]
    hashes = source["hashes"]
    input_id = str(uuid.UUID(input_data["id"]))
    run_id = str(uuid.uuid4())
    result_id = str(uuid.uuid4())
    error = None
    evidence = []
    geometry = None
    settings = None
    status = "failed"
    try:
        version = importlib.metadata.version("ipctk")
        if version != "1.3.1":
            raise RuntimeError("Unsupported IPC Toolkit version " + version + "; install pinned ipctk==1.3.1.")
        import ipctk
        geometry_item, settings, evidence = experiment(ipctk, panels, body_vertices, body_faces)
        geometry = [geometry_item]
        status = "completed"
        error = "IPC Toolkit CCD component experiment completed; not cloth dynamics, drape, full-garment assembly, fit, or physical validation."
    except Exception as exc:
        error = f"{type(exc).__name__}: {exc}"
        evidence = ["No admitted solver geometry emitted.", "Input file SHA-256: " + input_digest]
    elapsed_ms = (time.perf_counter() - start_clock) * 1000.0
    result = {
        "schemaVersion": 1, "id": result_id, "runId": run_id, "inputId": input_id, "inputHash": hashes["input"],
        "scope": "panel-contact-experiment", "status": status,
        "validation": "experimental-only" if status == "completed" else "not-validated",
        "geometry": geometry, "diagnostics": {"message": error, "evidence": evidence}, "hashes": hashes,
    }
    source_identity = {
        key: source[key] for key in (
            "garmentId", "revisionId", "specificationId", "specificationRevisionId",
            "patternId", "patternRevisionId", "sizeId", "modelId", "modelRevisionId",
            "materialId", "materialRevision", "meshGeneratorVersion",
        )
    }
    run = {
        "schemaVersion": 1, "id": run_id, "inputId": input_id, "inputHash": hashes["input"],
        "sourceIdentity": source_identity, "sourceHashes": hashes,
        "solver": SOLVER, "solverVersion": "1.3.1", "settings": settings, "status": status,
        "startedAt": started, "finishedAt": utc_now(), "durationMs": elapsed_ms,
        "exitCode": 0 if status == "completed" else 2, "log": error,
        "outputHash": canonical_hash(result) if status == "completed" else None,
    }
    write_outputs(args.output, result, run)
    return 0 if status == "completed" else 2


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print(f"{type(exc).__name__}: {exc}; outputs were left unchanged.", file=sys.stderr)
        sys.exit(2)
