#!/usr/bin/env python3
"""Offline MuJoCo thin-shell feasibility: authored coupon and one authored side seam."""
import argparse
from dataclasses import dataclass
import json
import math
import os
from pathlib import Path
import sys
import tempfile
import time
import uuid
from xml.etree import ElementTree as ET

import numpy as np

from run import CONTRACTS, canonical_hash, offline_schema, utc_now, validate_input


PROFILE = json.loads((CONTRACTS / "cloth-fixture-profile-v1.json").read_text(encoding="utf-8"))
SCHEMA = json.loads((CONTRACTS / "cloth-experiment.schema.json").read_text(encoding="utf-8"))
MATERIAL = PROFILE["material"]
FIXTURE = PROFILE["fixture"]
INTEGRATION = PROFILE["integration"]
LIMITS = PROFILE["limits"]
MAX_SNAPSHOT_BYTES = 16 * 1024 * 1024
POSITION_EPS_M = 1e-8


class Unsupported(ValueError):
    """Valid authoring snapshot outside the supported experiment profile."""


@dataclass
class Panel:
    id: str
    rest: np.ndarray
    faces: np.ndarray
    pins: list[int]


def strict_json(data):
    def unique(pairs):
        result = dict(pairs)
        if len(result) != len(pairs):
            raise ValueError("JSON object contains duplicate fields.")
        return result

    def reject(constant):
        raise ValueError(f"Non-finite JSON constant {constant}.")

    return json.loads(data.decode("utf-8"), object_pairs_hook=unique, parse_constant=reject)


def read_snapshot(path):
    with path.open("rb") as file:
        data = file.read(MAX_SNAPSHOT_BYTES + 1)
    if len(data) > MAX_SNAPSHOT_BYTES:
        raise ValueError("Authoring snapshot exceeds 16 MiB.")
    snapshot = strict_json(data)
    validate_input(snapshot)
    return snapshot


def coupon(divisions):
    stride = divisions + 1
    vertices = np.array([[(i / divisions - 0.5) * FIXTURE["couponWidthM"], FIXTURE["initialYM"],
                          (j / divisions - 0.5) * FIXTURE["couponLengthM"]]
                         for j in range(stride) for i in range(stride)])
    triangles = []
    for j in range(divisions):
        for i in range(divisions):
            a = j * stride + i
            b, c, d = a + 1, a + stride, a + stride + 1
            triangles.extend(((a, c, d), (a, d, b)))
    return Panel("coupon", vertices, np.array(triangles), list(range(stride)))


def edge_chain(panel, edge_ids):
    chain = []
    for edge_id in edge_ids:
        edges = [e for e in panel["boundaryEdges"] if e["edgeId"] == edge_id]
        if not edges:
            raise Unsupported(f"Missing discrete boundary {edge_id}.")
        for edge in edges:
            if chain and chain[-1] != edge["from"]:
                raise Unsupported(f"Boundary {edge_id} is not a continuous directed chain.")
            if not chain:
                chain.append(edge["from"])
            chain.append(edge["to"])
    if len(set(chain)) != len(chain) or any(i >= len(panel["vertices"]) for i in chain):
        raise Unsupported("Cloth fixture requires unique, resolved edge vertices.")
    return chain


def equal_seam(seam):
    if seam["relationship"] != "equal-length" or seam["ratio"] != 1:
        raise Unsupported(f"{seam['id']}: {seam['relationship']} ratio {seam['ratio']:.6g} is not supported by node coincidence.")
    if abs(seam["lengthA"] - seam["lengthB"]) > POSITION_EPS_M:
        raise Unsupported(f"{seam['id']}: the two discrete seam lengths must coincide.")


def lay_out(panel, chain, direction, pins):
    vertices = np.asarray(panel["vertices"], dtype=float)
    if not np.isfinite(vertices).all() or np.any(vertices[:, 2] != 0):
        raise Unsupported("Stitched fixtures require canonical flat rest coordinates.")
    delta = vertices[:, :2] - vertices[chain[0], :2]
    dx, dy = delta[chain[-1]]
    length = math.hypot(dx, dy)
    if length <= POSITION_EPS_M:
        raise Unsupported("Stitched fixtures require a nondegenerate straight seam.")
    dx, dy = dx / length, dy / length
    along = delta[:, 0] * dx + delta[:, 1] * dy
    across = -delta[:, 0] * dy + delta[:, 1] * dx
    if np.max(np.abs(across[chain])) > POSITION_EPS_M or np.any(np.diff(along[chain]) <= POSITION_EPS_M):
        raise Unsupported("Stitched fixtures require strictly ordered nodes on one straight seam line.")
    signs = (across.min() < -POSITION_EPS_M, across.max() > POSITION_EPS_M)
    if signs not in ((True, False), (False, True)):
        raise Unsupported("The authored panel crosses its supported flat seam line.")
    # Embed each planar piece without changing scale; the second may turn 180°
    # about the seam tangent so its interior is on the opposite side.
    positions = np.column_stack((across * direction * (-1 if signs[0] else 1),
                                 np.full(len(vertices), FIXTURE["initialYM"]), along - length / 2))
    return Panel(panel["pieceId"], positions, np.asarray(panel["triangles"], dtype=int), pins), length


def stitched_setup(snapshot):
    seam_id = FIXTURE["seamId"]
    seam = next(s for s in snapshot["seams"] if s["id"] == seam_id)
    authored = next(s for s in snapshot["pattern"]["seams"] if s["id"] == seam_id)
    equal_seam(seam)
    if any(seam[k] != authored[k] for k in ("orientation", "relationship", "ratio")):
        raise Unsupported("Discrete seam disagrees with its authored direction or relationship.")
    front, back = (next(p for p in snapshot["panels"] if p["pieceId"] == p_id) for p_id in ("front", "back"))
    if any(len(s["edgeIds"]) != 1 or s["pieceId"] != p["pieceId"] or p["materialGroup"] != "main"
           for s, p in ((authored["a"], front), (authored["b"], back))):
        raise Unsupported("Stitched fixture requires one front/back main-material side seam.")
    paths = [edge_chain(front, authored["a"]["edgeIds"]), edge_chain(back, authored["b"]["edgeIds"])]
    if seam["orientation"] == "opposed":
        paths[1].reverse()
    if len(paths[0]) != len(paths[1]):
        raise Unsupported("Different seam node counts require a barycentric sewing adapter.")
    pins = edge_chain(front, [FIXTURE["clampEdgeId"]])
    if set(pins) & set(paths[0]):
        raise Unsupported("Fixture clamp and seam must not share nodes.")
    a, length_a = lay_out(front, paths[0], -1, pins)
    b, length_b = lay_out(back, paths[1], 1, [])
    if abs(length_a - length_b) > POSITION_EPS_M or np.max(np.linalg.norm(a.rest[paths[0]] - b.rest[paths[1]], axis=1)) > POSITION_EPS_M:
        raise Unsupported("Authored seam nodes cannot coincide without scaling or remeshing.")
    # Check existing interpolated samples against their source edges *and* the
    # oriented arclength in the flat assembly. No nearest-vertex snapping.
    links = [{(p["vertexIds"][e["from"]], p["vertexIds"][e["to"]]): e
              for e in p["boundaryEdges"] if e["edgeId"] in authored[side]["edgeIds"]}
             for p, side in ((front, "a"), (back, "b"))]
    prior = -1.0
    for i, sample in enumerate(seam["samples"]):
        t = sample["normalizedArclength"]
        if t <= prior or (i == 0 and t != 0) or (i == len(seam["samples"]) - 1 and t != 1):
            raise Unsupported("Seam samples do not cover ordered normalized arclength.")
        prior = t
        for side, p, rest, edge_map in (("a", front, a.rest, links[0]), ("b", back, b.rest, links[1])):
            endpoint = sample[side]
            binding = endpoint["boundary"]
            edge = edge_map.get((binding["fromVertexId"], binding["toVertexId"]))
            if not edge or edge["edgeId"] != binding["edgeId"] or endpoint["pieceId"] != p["pieceId"]:
                raise Unsupported("Seam sample references an unrelated boundary segment.")
            u, v, w = edge["from"], edge["to"], binding["weight"]
            interpolated = (1 - w) * rest[u] + w * rest[v]
            source = (1 - w) * np.asarray(p["vertices"][u]) + w * np.asarray(p["vertices"][v])
            if (abs(interpolated[2] - (t - 0.5) * length_a) > POSITION_EPS_M
                    or np.linalg.norm(source - endpoint["point"]) > POSITION_EPS_M):
                raise Unsupported("Seam interpolation does not match its oriented source samples.")
    return [a, b], list(zip(*paths, strict=True))


def reject_complete_shirt(snapshot):
    unsupported = []
    for seam in snapshot["seams"]:
        try:
            equal_seam(seam)
        except Unsupported as exc:
            unsupported.append(str(exc))
    panels = ", ".join(panel["pieceId"] for panel in snapshot["panels"])
    raise Unsupported(f"Assembly preflight only: {panels}; {len(snapshot['seams'])} seams; "
                      f"{snapshot['reference']['poseId']} reference. {'; '.join(unsupported)}. "
                      "The fixture has no folded-seam, safe mutual/self-contact, or authored-body collision setup; no garment was integrated.")


def doubled_areas(points, faces):
    a, b, c = np.moveaxis(points[faces], 1, 0)
    return np.linalg.norm(np.cross(b - a, c - a), axis=1)


def validate_panel(panel):
    rest, faces = panel.rest, panel.faces
    if not np.isfinite(rest).all() or np.max(np.abs(rest)) > 2:
        raise Unsupported("Fixture vertices exceed the supported canonical bounds.")
    if faces.min() < 0 or faces.max() >= len(rest) or not np.all(doubled_areas(rest, faces) > 1e-10):
        raise Unsupported("Fixture requires valid nondegenerate indexed triangles.")
    edges = {}
    for face in faces.tolist():
        for a, b in zip(face, face[1:] + face[:1]):
            if np.linalg.norm(rest[a] - rest[b]) < 1e-4 or (a, b) in edges:
                raise Unsupported("Fixture has a tiny edge, invalid winding, or nonmanifold topology.")
            edges[a, b] = None
    if len(set(faces.flat)) != len(rest):
        raise Unsupported("Fixture contains unused nodes.")


def xml_numbers(values):
    return " ".join(str(v) for v in values)


def model_xml(panels, pairs, dt):
    root = ET.Element("mujoco", model=PROFILE["id"])
    ET.SubElement(root, "option", timestep=str(dt), gravity=xml_numbers(INTEGRATION["gravityMPerS2"]),
                  integrator=INTEGRATION["integrator"], solver=INTEGRATION["constraintSolver"],
                  jacobian=INTEGRATION["jacobian"], iterations=str(INTEGRATION["iterations"]),
                  tolerance=str(INTEGRATION["tolerance"]))
    ET.SubElement(root, "size", memory="64M")
    world = ET.SubElement(root, "worldbody")
    cloth = ET.SubElement(root, "deformable")
    equality = ET.SubElement(root, "equality")
    contact = dict(condim="3", friction=f"{MATERIAL['slidingFriction']} 0 0", gap="0", margin="0",
                   solref=xml_numbers(FIXTURE["contactSolref"]), solimp=xml_numbers(FIXTURE["contactSolimp"]))
    # The two bit masks give flex–plane pairs, never flex–flex pairs.
    ET.SubElement(world, "geom", name="fixture-plane", type="plane", pos=f"0 {FIXTURE['planeYM']} 0",
                  zaxis="0 1 0", size="2 2 0.02", contype="2", conaffinity="1", **contact)
    for panel in panels:
        validate_panel(panel)
        pinned = set(panel.pins)
        masses = np.zeros(len(panel.rest))
        # MuJoCo 3.3.7 shell bending requires dynamic nodes. The clamp is
        # an explicit world-point equality on each held node, not a mesh edit.
        # Barycentric area lumping gives each node its share of the panel mass.
        np.add.at(masses, panel.faces.ravel(), np.repeat(doubled_areas(panel.rest, panel.faces) * MATERIAL["arealDensityKgM2"] / 6, 3))
        names = []
        for i, p in enumerate(panel.rest):
            name = f"{panel.id}_{i}"
            names.append(name)
            point = ET.SubElement(world, "body", name=name, pos=xml_numbers(p))
            ET.SubElement(point, "inertial", pos="0 0 0", mass=str(masses[i]), diaginertia="1e-9 1e-9 1e-9")
            for axis in ("1 0 0", "0 1 0", "0 0 1"):
                ET.SubElement(point, "joint", type="slide", axis=axis)
            if i in pinned:
                ET.SubElement(equality, "connect", body1=name, anchor="0 0 0",
                              solref=xml_numbers(FIXTURE["clampSolref"]), solimp=xml_numbers(FIXTURE["clampSolimp"]))
        flex = ET.SubElement(cloth, "flex", name=panel.id, dim="2", radius=str(FIXTURE["contactRadiusM"]),
                             body=xml_numbers(names), element=xml_numbers(panel.faces.flat))
        ET.SubElement(flex, "contact", contype="1", conaffinity="2", selfcollide="none", internal="false", **contact)
        mode = FIXTURE["stitchedElasticity"] if pairs else FIXTURE["couponElasticity"]
        ET.SubElement(flex, "elasticity", elastic2d=mode, young=str(MATERIAL["youngPa"]), poisson=str(MATERIAL["poissonRatio"]),
                      damping=str(MATERIAL["stiffnessDampingS"]), thickness=str(MATERIAL["thicknessM"]))
    for a, b in pairs:
        ET.SubElement(equality, "connect", body1=f"front_{a}", body2=f"back_{b}", anchor="0 0 0",
                      solref=xml_numbers(FIXTURE["seamSolref"]), solimp=xml_numbers(FIXTURE["seamSolimp"]))
    return ET.tostring(root, encoding="unicode")


def final_metrics(panels, positions, pairs):
    displacements, ratios, area_ratios, pins = [], [], [], [0.0]
    for panel, xyz in zip(panels, positions, strict=True):
        rest, faces = panel.rest, panel.faces
        displacements.append(np.max(np.linalg.norm(xyz - rest, axis=1)))
        ratios.extend((np.linalg.norm(xyz[faces[:, i]] - xyz[faces[:, i - 1]], axis=1)
                       / np.linalg.norm(rest[faces[:, i]] - rest[faces[:, i - 1]], axis=1)) for i in range(3))
        area_ratios.append(np.min(doubled_areas(xyz, faces) / doubled_areas(rest, faces)))
        pins.append(np.max(np.linalg.norm(xyz[panel.pins] - rest[panel.pins], axis=1), initial=0))
    seam_gap = None
    if pairs:
        a, b = np.asarray(pairs).T
        seam_gap = float(np.max(np.linalg.norm(positions[0][a] - positions[1][b], axis=1)))
    return {"maxDisplacementM": float(max(displacements)), "minEdgeRatio": float(min(r.min() for r in ratios)),
            "maxEdgeRatio": float(max(r.max() for r in ratios)), "minTriangleAreaRatio": float(min(area_ratios)),
            "maxPinErrorM": float(max(pins)), "finalPlanePenetrationM": penetration(positions), "maxSeamGapM": seam_gap}


def penetration(positions):
    # Triangle interiors are convex combinations of their vertices; for a plane
    # this bound checks the whole midsurface plus the solver's declared radius.
    return max(0.0, FIXTURE["planeYM"] + FIXTURE["contactRadiusM"] - min(float(p[:, 1].min()) for p in positions))


def integrate(panels, pairs, settings):
    import mujoco

    if mujoco.__version__ != PROFILE["solver"]["version"]:
        raise Unsupported(f"Install pinned MuJoCo {PROFILE['solver']['version']} before running this profile.")
    if (sum(len(p.rest) for p in panels) > INTEGRATION["maxVertices"]
            or sum(len(p.faces) for p in panels) > INTEGRATION["maxTriangles"]):
        raise Unsupported("Fixture exceeds the cloth vertex/triangle bounds; export a coarser panel resolution.")
    model = mujoco.MjModel.from_xml_string(model_xml(panels, pairs, settings["timeStepS"]))
    dynamic = sum(len(p.rest) for p in panels)
    equalities = len(pairs) + sum(len(p.pins) for p in panels)
    if model.nflex != len(panels) or model.neq != equalities or model.nv != 3 * dynamic:
        raise RuntimeError("Compiled flex count, clamp/stitch constraints or dynamic degrees of freedom differ from setup.")
    data = mujoco.MjData(model)
    mujoco.mj_forward(model, data)
    if data.ncon or np.max(np.abs(data.qfrc_spring), initial=0.0) > 1e-8:
        raise RuntimeError("Initial unloaded cloth is not stress-free or is already in contact.")
    slices = []
    for i, p in enumerate(panels):
        adr = model.flex_vertadr[i]
        begin, count = model.flex_elemadr[i] * 3, model.flex_elemnum[i] * 3
        if model.flex_vertnum[i] != len(p.rest) or not np.array_equal(model.flex_elem[begin:begin + count].reshape(-1, 3), p.faces):
            raise RuntimeError("Compiled cloth topology changed.")
        section = data.flexvert_xpos[adr:adr + len(p.rest)]
        if not np.allclose(section, p.rest, rtol=0, atol=1e-10):
            raise RuntimeError("Compiled rest placement differs from the declared fixture.")
        slices.append(section)

    peak_penetration, peak_speed, contact_steps = 0.0, 0.0, 0
    seam_indices = np.asarray(pairs).T if pairs else None
    peak_seam_gap = 0.0 if pairs else None
    for step in range(settings["steps"]):
        mujoco.mj_step(model, data)
        if np.any(data.warning.number) or not np.isfinite(data.qvel).all() or not np.isfinite(data.flexvert_xpos).all():
            raise RuntimeError(f"MuJoCo emitted a warning or nonfinite state at step {step + 1}.")
        peak_speed = max(peak_speed, float(np.linalg.norm(data.qvel.reshape(-1, 3), axis=1).max()))
        peak_penetration = max(peak_penetration, penetration(slices))
        if seam_indices is not None:
            a, b = seam_indices
            peak_seam_gap = max(peak_seam_gap, float(np.linalg.norm(slices[0][a] - slices[1][b], axis=1).max()))
        contact_steps += int(data.ncon > 0)
        if peak_speed > LIMITS["maxSpeedMPerS"] or peak_penetration > LIMITS["maxPlanePenetrationM"]:
            raise RuntimeError(f"Stability/contact bound at step {step + 1}: speed {peak_speed:.8g} m/s, plane penetration {peak_penetration:.8g} m.")
        if peak_seam_gap is not None and peak_seam_gap > LIMITS["maxSeamGapM"]:
            raise RuntimeError(f"Stitch separation exceeded the allowed gap at step {step + 1}: {peak_seam_gap:.8g} m.")
    # mj_step integrates qpos after calculating positions/contact at t_i.
    # Refresh once to report geometry for the actual final integrated state.
    mujoco.mj_forward(model, data)
    if np.any(data.warning.number) or abs(data.time - INTEGRATION["horizonS"]) > 1e-9 or not np.isfinite(data.flexvert_xpos).all():
        raise RuntimeError("Final solver state or fixed horizon is invalid.")
    d = final_metrics(panels, slices, pairs)
    d.update(peakPlanePenetrationM=max(peak_penetration, d["finalPlanePenetrationM"]), contactSteps=contact_steps,
             peakSeamGapM=max(peak_seam_gap, d["maxSeamGapM"]) if pairs else None, peakSpeedMPerS=peak_speed)
    if (not all(v is None or math.isfinite(v) for v in d.values()) or not contact_steps
            or d["maxDisplacementM"] < LIMITS["minDisplacementM"] or max(1 - d["minEdgeRatio"], d["maxEdgeRatio"] - 1) < LIMITS["minEdgeChange"]
            or d["minEdgeRatio"] < LIMITS["minEdgeRatio"] or d["maxEdgeRatio"] > LIMITS["maxEdgeRatio"]
            or d["minTriangleAreaRatio"] < LIMITS["minTriangleAreaRatio"] or d["maxPinErrorM"] > LIMITS["maxPinErrorM"]
            or d["peakPlanePenetrationM"] > LIMITS["maxPlanePenetrationM"]
            or (pairs and d["peakSeamGapM"] > LIMITS["maxSeamGapM"])):
        raise RuntimeError(f"Fixed-horizon numerical gates failed: {json.dumps(d)}")
    geometry = [{"pieceId": p.id, "vertices": xyz.tolist(), "triangles": p.faces.tolist()}
                for p, xyz in zip(panels, slices, strict=True)]
    return geometry, d


def execute(snapshot, kind, dt, divisions):
    started, clock = utc_now(), time.perf_counter()
    settings = {"timeStepS": dt, "steps": round(INTEGRATION["horizonS"] / dt),
                "couponDivisions": divisions if kind == "deformable-coupon" else None,
                "seamId": FIXTURE["seamId"] if kind == "stitched-panels" else None}
    geometry = diagnostics = None
    try:
        if kind == "shirt-preflight":
            reject_complete_shirt(snapshot)
        panels, pairs = ([coupon(divisions)], []) if kind == "deformable-coupon" else stitched_setup(snapshot)
        geometry, diagnostics = integrate(panels, pairs, settings)
        status, termination = "completed", "fixed-horizon"
    except Unsupported as exc:
        status, termination = "unsupported", str(exc)
    except (ImportError, ValueError, RuntimeError) as exc:
        status, termination = "failed", str(exc)
    result = {"format": "onyou-cloth-experiment", "schemaVersion": 1, "id": str(uuid.uuid4()), "kind": kind,
              "status": status, "termination": termination[:2048] or status, "snapshotId": snapshot["id"],
              "snapshotSource": snapshot["source"], "solver": PROFILE["solver"], "settings": settings,
              "profileSha256": canonical_hash(PROFILE), "startedAt": started, "finishedAt": utc_now(),
              "durationMs": (time.perf_counter() - clock) * 1000, "diagnostics": diagnostics, "geometry": geometry,
              "geometrySha256": canonical_hash(geometry) if geometry is not None else None, "recordSha256": None}
    result["recordSha256"] = canonical_hash(result)
    offline_schema().evolve(schema=SCHEMA).validate(result)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, required=True, help="Exact Studio simulation-input JSON (private authoring snapshot)")
    parser.add_argument("--output", type=Path, required=True, help="New offline cloth experiment JSON")
    parser.add_argument("--kind", required=True, choices=("deformable-coupon", "stitched-panels", "shirt-preflight"))
    parser.add_argument("--timestep", type=float, choices=INTEGRATION["timeStepsS"],
                        help="Default: 100 µs for coupon, 50 µs for stitched panels and preflight")
    parser.add_argument("--divisions", type=int, choices=FIXTURE["couponDivisions"], help="Coupon only (default: 8 subdivisions per axis)")
    args = parser.parse_args()
    if args.divisions is not None and args.kind != "deformable-coupon":
        parser.error("--divisions applies only to the authored coupon; choose stitched resolution in Studio.")
    if args.input.resolve() == args.output.resolve():
        parser.error("Use a separate output path; no snapshot may be overwritten.")
    snapshot = read_snapshot(args.input)
    dt = args.timestep or INTEGRATION["timeStepsS"][0 if args.kind == "deformable-coupon" else 1]
    result = execute(snapshot, args.kind, dt, args.divisions or FIXTURE["couponDivisions"][0])
    temp = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", dir=args.output.parent, encoding="utf-8", delete=False) as file:
            temp = Path(file.name)
            json.dump(result, file, allow_nan=False, separators=(",", ":"))
            file.write("\n")
        os.replace(temp, args.output)
    finally:
        if temp is not None:
            temp.unlink(missing_ok=True)
    print(json.dumps({"status": result["status"], "termination": result["termination"], "durationMs": result["durationMs"],
                      "diagnostics": result["diagnostics"], "geometrySha256": result["geometrySha256"]}))
    return 0 if result["status"] == "completed" else 2


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print(f"{type(exc).__name__}: {exc}; prior output was left unchanged.", file=sys.stderr)
        sys.exit(2)
