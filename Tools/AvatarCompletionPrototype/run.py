#!/usr/bin/env python3
"""Deterministic, nonpersonal avatar completion evidence; synthetic only.

Run from any directory: python3 Tools/AvatarCompletionPrototype/run.py --output /tmp/avatar-evidence
The fitter receives only the CC0 neutral mesh and visible correspondences. Truth targets
are retained by the evaluator and never passed into fit(). Correspondence IDs and sensor
calibration are synthetic conveniences, not solved real-world registration.
"""
from __future__ import annotations
import argparse, hashlib, json, math, random, struct, uuid
from datetime import datetime, timezone
from functools import lru_cache
from pathlib import Path
from jsonschema import Draft202012Validator, FormatChecker
from referencing import Registry, Resource

ROOT = Path(__file__).resolve().parents[2]
SCHEMAS = ROOT / "Shared/Contracts"
ASSET = ROOT / "DevelopmentAssets/HumanShowcase/human-showcase-v1.bin"
EXPECTED = "6977bd1aeba54c9f4ef82f9d7f9b8b996d030b2758e226b61dcb9fbccfe4f6e9"
FRAME = "onyou-y-up-m"
MAX_VERTICES, MAX_TRIANGLES, MAX_OBSERVATIONS = 100_000, 200_000, 100_000
def load_schema(name):
    schema = json.loads((SCHEMAS / name).read_text())
    Draft202012Validator.check_schema(schema)
    return schema
@lru_cache(maxsize=5)
def validator(name):
    schema = load_schema(name)
    registry = Registry()
    region = load_schema("region-evidence.schema.json")
    registry = registry.with_resource(region["$id"], Resource.from_contents(region))
    return Draft202012Validator(schema, format_checker=FormatChecker(), registry=registry)
def validate_record(name, value):
    errors = sorted(validator(name).iter_errors(value), key=lambda e: list(map(str,e.absolute_path)))
    if errors:
        raise ValueError(f"{name}: {errors[0].message}")
    return value
def finite_vec3(value):
    return isinstance(value,(list,tuple)) and len(value)==3 and all(type(x) in (float,int) and math.isfinite(x) and abs(x)<=10 for x in value)

def record_hash(value):
    return hashlib.sha256(json.dumps(value,sort_keys=True,separators=(",",":"),allow_nan=False).encode("utf8")).hexdigest()

def record_identity(kind,value):
    content={key:item for key,item in value.items() if key!="id"}
    return str(uuid.uuid5(uuid.NAMESPACE_URL,f"onyou-{kind}-v1:{record_hash(content)}"))

def load_body():
    data = ASSET.read_bytes(); digest = hashlib.sha256(data).hexdigest()
    if len(data)>4_000_000 or digest != EXPECTED or data[:8] != b"FCHUMAN1" or struct.unpack_from("<I", data, 8)[0] != 1:
        raise ValueError("Pinned CC0 body asset mismatch or resource limit")
    pos = 12; vertices = indices = None
    for kind in range(4):
        if pos + 13 > len(data): raise ValueError("Truncated mesh header")
        k, nv, ni, ng = struct.unpack_from("<BIII", data, pos); pos += 13
        if k != kind or nv < 3 or nv > MAX_VERTICES or ni < 3 or ni % 3 or ni//3 > MAX_TRIANGLES or ng > MAX_VERTICES:
            raise ValueError("Invalid mesh header or resource bound")
        byte_count=nv*24+ni*2+ng*4
        if pos+byte_count>len(data): raise ValueError("Truncated mesh data")
        raw_vertices=[struct.unpack_from("<6f",data,pos+i*24) for i in range(nv)]
        if any(not math.isfinite(x) for v in raw_vertices for x in v): raise ValueError("Non-finite source vertex")
        raw_indices=list(struct.unpack_from(f"<{ni}H",data,pos+nv*24))
        if any(i>=nv for i in raw_indices): raise ValueError("Source index out of range")
        if kind==0:
            vertices=[tuple(map(float,v[:3])) for v in raw_vertices]; indices=raw_indices
        pos += byte_count
    if pos != len(data): raise ValueError("Trailing mesh bytes")
    return vertices, indices, digest

def validate_observation(value, vertex_count, asset_hash):
    validate_record("observation-set.schema.json",value)
    if value["sourceSha256"]!=asset_hash or value["frameId"]!=FRAME or len(value["observations"])>min(MAX_OBSERVATIONS,vertex_count):
        raise ValueError("Observation source, frame, or resource limit mismatch")
    if value["source"]!="synthetic" or value["registration"]["method"] not in ("synthetic-known-vertex-correspondence",None):
        raise ValueError("Unsupported evidence source or registration method")
    if value["registration"]["status"]=="registered" and (value["registration"]["calibrationValid"] is not True or value["registration"]["poseValid"] is not True):
        raise ValueError("Registered evidence requires explicitly valid synthetic calibration and pose")
    scale=value["scale"]
    if scale["status"]=="known" and (scale["valueM"] is None or not math.isfinite(scale["valueM"]) or abs(scale["valueM"]-1.0)>1e-9):
        raise ValueError("Normalized synthetic coordinates require one meter per source unit, not a supplied body height")
    if scale["status"]!="known" and scale["valueM"] is not None: raise ValueError("Unknown/invalid scale must not carry a value")
    seen=set(); observed={}
    for point in value["observations"]:
        key=point["pointId"]
        if not key.isdecimal() or str(int(key))!=key or int(key)>=vertex_count or key in seen or point["support"]!="observed" or point["residualM"] is not None or not finite_vec3(point["positionM"]):
            raise ValueError("Malformed, duplicate, out-of-range, nonfinite, or unsupported observation")
        seen.add(key); observed[int(key)]=tuple(point["positionM"])
    return observed

def fit(prior, observation, asset_hash):
    if not 3<=len(prior)<=MAX_VERTICES or any(not finite_vec3(p) for p in prior):
        raise ValueError("Invalid or oversized prior mesh")
    observed=validate_observation(observation,len(prior),asset_hash)
    registered=(observation["registration"]["status"]=="registered" and observation["registration"]["calibrationValid"] is True and observation["registration"]["poseValid"] is True)
    scale_known=observation["scale"]["status"]=="known"
    if not registered or not scale_known or len(observed)<100: return list(prior),"abstained",None,observed
    scales=[]
    for axis in range(3):
        denom=sum(prior[i][axis]**2 for i in observed)
        if denom<1e-8: return list(prior),"abstained",None,observed
        scales.append(max(.90,min(1.10,sum(prior[i][axis]*p[axis] for i,p in observed.items())/denom)))
    return [tuple(p[a]*scales[a] for a in range(3)) for p in prior],"fitted",scales,observed

def truth_mesh(points, scenario):
    result=[]
    for x,y,z in points:
        dx,dy,dz=1.035*x,1.012*y,0.985*z
        if scenario=="heldout_local_shape":
            dz += 0.045*math.exp(-((y-1.05)/0.20)**2)*max(0.0,1.0-abs(x)/0.26)
        result.append((dx,dy,dz))
    return result

def capture(truth, scenario, rng):
    observed={}
    for i,p in enumerate(truth):
        x,y,z=p
        if scenario in ("missing_rear","missing_rear_lower") and z < -0.025: continue
        if scenario in ("missing_lower","missing_rear_lower") and y < 0.48: continue
        if scenario=="heldout_local_shape" and i%5==0: continue
        if scenario=="sparse" and i%25: continue
        if scenario=="occlusion" and (x*x+z*z < .03 and .55<y<1.55): continue
        if scenario=="sparse_noisy_occlusion" and (i%17 or (x*x+z*z<.03 and .55<y<1.55)): continue
        noise=0.003 if scenario in ("noisy","sparse_noisy_occlusion") else 0.0
        observed[i]=tuple(v+rng.gauss(0,noise) for v in p)
    return observed


def rmse(pred, target, ids):
    if not ids: return None
    return math.sqrt(sum(sum((pred[i][a]-target[i][a])**2 for a in range(3)) for i in ids)/len(ids))
def observation_rmse(pred, observed):
    if not observed: return None
    return math.sqrt(sum(sum((pred[i][a]-p[a])**2 for a in range(3)) for i,p in observed.items())/len(observed))

def encode_ply(points, indices, support):
    if len(points)>MAX_VERTICES or len(indices)//3>MAX_TRIANGLES or len(indices)%3: raise ValueError("PLY topology/resource limit")
    lines=["ply","format ascii 1.0","comment synthetic nonpersonal evidence",f"element vertex {len(points)}","property float x","property float y","property float z","property uchar red","property uchar green","property uchar blue",f"element face {len(indices)//3}","property list uchar int vertex_indices","end_header"]
    for i,p in enumerate(points):
        if not finite_vec3(p): raise ValueError("Nonfinite output mesh vertex")
        color=(0,180,255) if i in support else (150,150,150)
        lines.append(f"{p[0]:.7f} {p[1]:.7f} {p[2]:.7f} {color[0]} {color[1]} {color[2]}")
    for j in range(0,len(indices),3):
        tri=indices[j:j+3]
        if len(set(tri))<3 or any(i<0 or i>=len(points) for i in tri): raise ValueError("Invalid output triangle")
        lines.append(f"3 {tri[0]} {tri[1]} {tri[2]}")
    return ("\n".join(lines)+"\n").encode("ascii")

def write_ply(path, points, indices, support):
    path.write_bytes(encode_ply(points,indices,support))
def validate_ply(path, expected_vertices, expected_indices):
    if path.stat().st_size>20_000_000: raise ValueError("PLY resource limit")
    raw=path.read_bytes()
    if len(raw)>20_000_000: raise ValueError("PLY resource limit")
    lines=raw.decode("ascii").splitlines()
    if "end_header" not in lines: raise ValueError("Malformed PLY")
    end=lines.index("end_header"); header=lines[:end]
    nv=int(next(x.split()[-1] for x in header if x.startswith("element vertex ")))
    nf=int(next(x.split()[-1] for x in header if x.startswith("element face ")))
    body=lines[end+1:]
    if nv!=len(expected_vertices) or nf*3!=len(expected_indices) or len(body)!=nv+nf: raise ValueError("PLY topology/count mismatch")
    positions=[]
    for row in body[:nv]:
        parts=row.split()
        if len(parts)!=6: raise ValueError("Malformed PLY vertex")
        p=tuple(float(x) for x in parts[:3])
        if not finite_vec3(p): raise ValueError("Nonfinite PLY position")
        if p!=tuple(float(f"{x:.7f}") for x in expected_vertices[len(positions)]): raise ValueError("PLY position differs from admitted fitted mesh")
        positions.append(p)
    tris=[]
    for row in body[nv:]:
        parts=row.split()
        if len(parts)!=4 or parts[0]!="3": raise ValueError("Malformed PLY face")
        tri=tuple(int(x) for x in parts[1:])
        if len(set(tri))!=3 or any(i<0 or i>=nv for i in tri): raise ValueError("PLY index out of range")
        tris.extend(tri)
    if tris!=expected_indices: raise ValueError("PLY topology mismatch")
    return hashlib.sha256(raw).hexdigest()

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--output",type=Path,required=True)
    args=ap.parse_args(); args.output.mkdir(parents=True,exist_ok=True)
    prior,indices,asset_hash=load_body()
    scenarios=["complete","missing_rear","missing_lower","missing_rear_lower","sparse","noisy","occlusion","sparse_noisy_occlusion","invalid_registration","unknown_scale","heldout_local_shape"]
    records=[]
    for name in scenarios:
        # Evaluator alone creates/retains truth; fitting sees only validated observations.
        truth=truth_mesh(prior,name); raw_obs=capture(truth,name,random.Random(20261128))
        registered=name!="invalid_registration"; scale_known=name!="unknown_scale"
        missing=[x for x in (["rear"] if "rear" in name else [])+(["lower"] if "lower" in name else [])]
        if name=="occlusion": missing=["anterior-torso-occlusion"]
        if name=="heldout_local_shape": missing=["evaluator-held-out-probes"]
        observation={"schemaVersion":1,"units":"m","frameId":FRAME,"source":"synthetic","sourceSha256":asset_hash,"registration":{"status":"registered" if registered else "unregistered","method":"synthetic-known-vertex-correspondence" if registered else None,"poseValid":True if registered else None,"calibrationValid":True if registered else None},"scale":{"status":"known" if scale_known else "unknown","unit":"m","valueM":1.0 if scale_known else None},"observations":[{"pointId":str(i),"positionM":list(raw_obs[i]),"support":"observed","residualM":None} for i in sorted(raw_obs)],"missingRegions":missing}
        observation["id"]=record_identity("observation-set",observation)
        fitted,status,scales,admitted=fit(prior,observation,asset_hash)
        visible=set(admitted); hidden=set(range(len(prior)))-visible
        observed_residual=observation_rmse(fitted,admitted)
        supported_truth=rmse(fitted,truth,visible); withheld_truth=rmse(fitted,truth,hidden)
        neutral_supported=rmse(prior,truth,visible); neutral_withheld=rmse(prior,truth,hidden)
        mesh_path=args.output/f"{name}-fit.ply"
        write_ply(mesh_path,fitted,indices,visible if status=="fitted" else set())
        mesh_hash=validate_ply(mesh_path,fitted,indices)
        repeated,repeat_status,repeat_scales,_=fit(prior,observation,asset_hash)
        repeat_hash=hashlib.sha256(encode_ply(repeated,indices,visible if repeat_status=="fitted" else set())).hexdigest()
        repeatable=(repeated==fitted and repeat_status==status and repeat_scales==scales and repeat_hash==mesh_hash)
        support_flags=["registered-observation-supported" if status=="fitted" and i in visible else ("unknown" if status=="abstained" and (not registered or not scale_known) else "prior-only") for i in range(len(prior))]
        descriptor={"schemaVersion":1,"format":"ply-ascii-v1","units":"m","frameId":FRAME,"sourceSha256":asset_hash,"meshSha256":mesh_hash,"vertexCount":len(fitted),"triangleCount":len(indices)//3,"supportFlags":support_flags,"validationStatus":"synthetic-illustrative"}
        descriptor["id"]=record_identity("avatar-descriptor",descriptor)
        validate_record("observation-set.schema.json",observation)
        validate_record("avatar-descriptor.schema.json",descriptor)
        run_id=str(uuid.uuid4())
        run={"schemaVersion":1,"id":run_id,"observationSetId":observation["id"],"observationSha256":record_hash(observation),"descriptorId":descriptor["id"],"algorithm":"visibility-masked-global-scale-v1","seed":20261128,"startedAt":datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00","Z"),"status":"abstained" if status=="abstained" else "completed","abstentionReason":"registration or metric scale unknown/invalid, or insufficient support" if status=="abstained" else None}
        validate_record("completion-run.schema.json",run)
        regions=[]
        for region,member in (("rear",lambda p:p[2]<-.025),("lower",lambda p:p[1]<.48),("upper-front",lambda p:p[1]>=.48 and p[2]>=-.025)):
            ids={i for i,p in enumerate(prior) if member(p)}; supported=ids&visible
            valid=registered and scale_known
            region_status=("unsupported" if not valid else ("missing" if not supported else ("partial" if supported!=ids else "observed")))
            region_support=("unknown" if not valid else ("prior-only" if status=="abstained" else ("observed" if supported==ids else ("weak" if supported else "prior-only"))))
            regions.append({"schemaVersion":1,"regionId":region,"status":region_status,"support":region_support,"observedCount":len(supported),"withheldCount":len(ids-supported),"residualRmseM":observation_rmse(fitted,{i:admitted[i] for i in supported}) if status=="fitted" else None,"sensitivityM":None})
        result={"schemaVersion":1,"runId":run_id,"status":"abstained" if status=="abstained" else "completed","meshSha256":mesh_hash,"observedRmseM":observed_residual,"supportedTruthRmseM":supported_truth,"withheldRmseM":withheld_truth,"neutralSupportedRmseM":neutral_supported,"neutralWithheldRmseM":neutral_withheld,"regionEvidence":regions,"claims":"synthetic-nonpersonal-only","statisticalStage":"BLOCKED_LICENSE_REVIEW"}
        validate_record("completion-result.schema.json",result)
        if result["runId"]!=run["id"] or descriptor["meshSha256"]!=result["meshSha256"] or observation["id"]!=run["observationSetId"] or descriptor["id"]!=run["descriptorId"] or record_hash(observation)!=run["observationSha256"]:
            raise ValueError("Run/result/descriptor binding mismatch")
        for suffix,value in (("observation",observation),("descriptor",descriptor),("run",run),("result",result)):
            (args.output/f"{name}-{suffix}.json").write_text(json.dumps(value,indent=2,allow_nan=False)+"\n")
        records.append({"scenario":name,"fitStatus":status,"observedCount":len(visible),"withheldCount":len(hidden),"observationResidualRmseM":observed_residual,"supportedTruthRmseM":supported_truth,"withheldTruthRmseM":withheld_truth,"neutralSupportedRmseM":neutral_supported,"neutralWithheldRmseM":neutral_withheld,"fittedScales":scales,"repeatableNumericsAndGeometryHash":repeatable,"deformation":"outside-global-scale-family" if name=="heldout_local_shape" else "global-axis-scale","registration":"synthetic-known-correspondence-not-camera-pose" if registered else "unsupported","scale":"synthetic-known" if scale_known else "unknown"})
    baseline=next(r for r in records if r["scenario"]=="complete")
    for record in records:
        record["sensitivityVsComplete"]={"supportedTruthRmseDeltaM":None if record["supportedTruthRmseM"] is None or baseline["supportedTruthRmseM"] is None else record["supportedTruthRmseM"]-baseline["supportedTruthRmseM"],"observationResidualRmseDeltaM":None if record["observationResidualRmseM"] is None or baseline["observationResidualRmseM"] is None else record["observationResidualRmseM"]-baseline["observationResidualRmseM"]}
    result_doc={"schemaVersion":1,"evidence":"synthetic-nonpersonal-only","assetSha256":asset_hash,"units":"m","records":records,"sensitivityBaseline":"complete-synthetic-capture","statisticalModel":"BLOCKED_LICENSE_REVIEW","productionGate":"NO_GO_personal_scan_admission_and_fit_claims_not_validated"}
    (args.output/"evaluation.json").write_text(json.dumps(result_doc,indent=2,allow_nan=False)+"\n")
if __name__=="__main__": main()
