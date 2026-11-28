#!/usr/bin/env python3
"""Bounded IPC Toolkit contact experiment; it is not a cloth or garment solver."""
import argparse
import datetime
import hashlib
import importlib.metadata
import json
import math
import pathlib
import sys
import uuid

import numpy as np
import rfc8785


SOLVER = "ipc-toolkit-1.3.1"
HEX = set("0123456789abcdef")


def utc_now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")


def canonical_hash(value):
    return hashlib.sha256(rfc8785.dumps(value)).hexdigest()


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
    if not isinstance(data, dict) or data.get("schemaVersion") != 1 or data.get("status") != "ready":
        raise ValueError("Unsupported SimulationInput contract.")
    if data.get("scope") != "panel-contact-experiment" or data.get("units") != "m":
        raise ValueError("Only SI panel-contact-experiment inputs are accepted.")
    source = data.get("source")
    if not isinstance(source, dict) or source.get("solver") != SOLVER:
        raise ValueError("Input does not target pinned IPC Toolkit 1.3.1.")
    hashes = source.get("hashes")
    expected_keys = {"specification", "pattern", "size", "material", "model", "mesh", "input"}
    if not isinstance(hashes, dict) or set(hashes) != expected_keys:
        raise ValueError("Input lineage hashes are incomplete.")
    if any(not isinstance(value, str) or len(value) != 64 or set(value) - HEX for value in hashes.values()):
        raise ValueError("Input contains an invalid lineage hash.")
    panels, seams = data.get("panels"), data.get("seams")
    if not isinstance(panels, list) or len(panels) != 5 or not isinstance(seams, list) or len(seams) != 15:
        raise ValueError("Expected the actual five Goal3 panels and 15 directed seam records.")
    for panel in panels:
        validate_mesh(panel.get("vertices"), panel.get("triangles"), "Panel " + str(panel.get("pieceId")))
    reference = data.get("reference")
    if not isinstance(reference, dict) or reference.get("modelId") != source.get("modelId"):
        raise ValueError("Reference model identity is missing or stale.")
    body = reference.get("body", {})
    body_vertices, body_faces = validate_mesh(body.get("vertices"), np.asarray(body.get("triangles", [])).reshape(-1, 3), "Reference body")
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


def experiment(ipctk, panels, body_vertices, body_faces):
    panel = next((item for item in panels if item.get("pieceId") == "front"), panels[0])
    p_vertices, p_faces = validate_mesh(panel["vertices"], panel["triangles"], "Selected panel")
    # Keep actual panel shape/scale. Align its center with the model torso and
    # sweep along model +Z from in front of the reference through its volume.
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
    faces = np.vstack((p_faces, body_faces + len(p_vertices)))
    edges = ipctk.edges(faces)
    mesh = ipctk.CollisionMesh(start, edges, faces)
    # IPC's filter excludes intra-panel and intra-reference pairs: only the
    # actual moving panel and authored body obstacle can contact.
    mesh.can_collide = lambda i, j: (i < len(p_vertices)) != (j < len(p_vertices))
    broad_phase = ipctk.BroadPhaseMethod.HASH_GRID
    narrow_phase = ipctk.TightInclusionCCD()
    alpha = float(ipctk.compute_collision_free_stepsize(mesh, start, end, minimum_separation, broad_phase, narrow_phase))
    if not math.isfinite(alpha) or alpha < 0 or alpha > 1:
        raise RuntimeError("IPC returned an invalid collision-free step fraction.")
    if alpha >= 1.0:
        raise RuntimeError("The panel sweep did not contact the reference; no experiment result is admitted.")
    if alpha <= 0.0:
        raise RuntimeError("The initial panel placement is already in contact; no positive safe prefix exists.")
    epsilon = min(1e-4, (1.0 - alpha) * 0.25)
    contact_end = start + (end - start) * min(1.0, alpha + epsilon)
    if not ipctk.is_step_collision_free(mesh, start, contact_end, minimum_separation, broad_phase, narrow_phase):
        raise RuntimeError("IPC maximal prefix was not followed by a CCD-confirmed contact bracket.")
    safe_vertices = dynamic_start + (dynamic_end - dynamic_start) * alpha
    output = {"pieceId": panel["pieceId"], "vertices": safe_vertices.tolist(), "triangles": panel["triangles"]}
    settings = {"experiment": "single-panel-linear-sweep-ccd-v1", "panelPieceId": panel["pieceId"],
                "initialClearanceM": 0.02, "penetrationTargetM": 0.02, "minimumSeparationM": minimum_separation,
                "initialTranslation": initial.tolist(), "targetTranslation": target.tolist(),
                "dynamicVertexCount": len(p_vertices), "referenceVertexCount": len(body_vertices),
                "collisionFilter": "panel-reference-only", "broadPhase": "HASH_GRID", "narrowPhase": "TIGHT_INCLUSION",
                "resultConfiguration": "maximal-collision-free-prefix"}
    evidence = [f"IPC compute_collision_free_stepsize returned alpha={alpha:.17g}.",
                "IPC is_step_collision_free confirmed contact in the next bounded prefix interval.",
                f"Actual panel triangles: {len(p_faces)}; actual reference triangles: {len(body_faces)}.",
                "Output is the rigidly translated safe-prefix panel in authored reference WORLD metres (+Y up, +Z front)."]
    return output, settings, evidence


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True, type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    args = parser.parse_args()
    started = utc_now()
    input_data = {}
    input_digest = "0" * 64
    error = None
    status = "failed"
    geometry = None
    settings = {"experiment": "single-panel-linear-sweep-ccd-v1", "panelPieceId": "unknown",
                "initialClearanceM": 0.02, "penetrationTargetM": 0.02, "minimumSeparationM": 0.001,
                "initialTranslation": [0.0, 0.0, 0.0], "targetTranslation": [0.0, 0.0, 0.0],
                "dynamicVertexCount": 3, "referenceVertexCount": 3, "collisionFilter": "panel-reference-only",
                "broadPhase": "HASH_GRID", "narrowPhase": "TIGHT_INCLUSION", "resultConfiguration": "maximal-collision-free-prefix"}
    evidence = []
    try:
        input_bytes = args.input.read_bytes()
        input_digest = hashlib.sha256(input_bytes).hexdigest()
        input_data = json.loads(input_bytes.decode("utf-8"), parse_constant=lambda value: (_ for _ in ()).throw(ValueError("Non-finite JSON value: " + value)))
        panels, body_vertices, body_faces = validate_input(input_data)
        version = importlib.metadata.version("ipctk")
        if version != "1.3.1":
            raise RuntimeError("Unsupported IPC Toolkit version " + version + "; install pinned ipctk==1.3.1.")
        import ipctk
        geometry_item, settings, evidence = experiment(ipctk, panels, body_vertices, body_faces)
        geometry = [geometry_item]
        status = "completed"
        error = "IPC Toolkit CCD component experiment completed. This is not cloth dynamics, drape, full-garment assembly, fit, or physical validation."
    except Exception as exc:
        error = f"{type(exc).__name__}: {exc}"
        evidence = ["No admitted solver geometry emitted.", "Input file SHA-256: " + input_digest]
    hashes = input_data.get("source", {}).get("hashes", {}) if isinstance(input_data, dict) else {}
    required = {"specification", "pattern", "size", "material", "model", "mesh", "input"}
    if not isinstance(hashes, dict) or set(hashes) != required or any(not isinstance(value, str) or len(value) != 64 or set(value) - HEX for value in hashes.values()):
        hashes = {key: "0" * 64 for key in required}
    try:
        input_id = str(uuid.UUID(input_data.get("id")))
    except (ValueError, TypeError, AttributeError):
        input_id = str(uuid.UUID(int=0))
    run_id = str(uuid.uuid4())
    result = {"schemaVersion": 1, "id": str(uuid.uuid4()), "runId": run_id, "inputId": input_id, "inputHash": hashes["input"],
              "scope": "panel-contact-experiment", "status": status, "validation": "experimental-only" if status == "completed" else "not-validated",
              "geometry": geometry, "diagnostics": {"message": error, "evidence": evidence}, "hashes": hashes}
    run = {"schemaVersion": 1, "id": run_id, "inputId": input_id, "inputHash": hashes["input"], "solver": SOLVER, "solverVersion": "1.3.1",
           "settings": settings, "status": status, "startedAt": started, "finishedAt": utc_now(),
           "exitCode": 0 if status == "completed" else 2, "log": error, "outputHash": canonical_hash(result) if status == "completed" else None}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    args.output.with_name(args.output.stem + ".run.json").write_text(json.dumps(run, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    return 0 if status == "completed" else 2


if __name__ == "__main__":
    sys.exit(main())
