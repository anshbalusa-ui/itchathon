# Avatar completion evidence prototype

This folder is an isolated research harness. In a Python environment, install `python3 -m pip install -r Tools/AvatarCompletionPrototype/requirements.txt`, then run `python3 Tools/AvatarCompletionPrototype/run.py --output /tmp/avatar-evidence`. It reads the checked-in authored body asset and emits one indexed PLY per scenario plus schema-validated observation, descriptor, run, result JSON and evaluator report. Runtime validation uses pinned `jsonschema` and the five shared contracts.

## Truth / evidence boundary

The pinned `DevelopmentAssets/HumanShowcase/human-showcase-v1.bin` body mesh is authored, fictional, and CC0. The harness creates deterministic axis-scale truth plus a localized torso deformation outside the fitter's global-axis-scale model family. It emits complete, separately rear-missing and lower-missing, combined rear/lower-missing, sparse, noisy, occlusion, sparse/noisy/occluded, invalid-registration, unknown-scale, and withheld-shape cases. Synthetic vertex correspondences and scale are explicitly labeled conveniences, not solved camera registration. The fitter receives only a validated observation record and neutral prior; withheld target coordinates remain evaluator-local and are not serialized in observation artifacts. Missing samples are absent, never represented by zero depth.

The bounded scale-only least-squares fitter does not solve camera pose. Fewer than 100 registered points, unregistered observations or unknown metric scale abstain; contradictory claims of valid registration with invalid calibration are rejected. Neutral abstention output is not a completed fit and remains prior-only or unknown. Metric scale means meters per source unit (1 after normalization), not a supplied body height. Reports use RMS Euclidean point distance in meters, distinguishing residual against admitted noisy samples from evaluator-only supported/withheld truth error and neutral-comparator error. Scenario deltas compare with complete synthetic capture. A repeated fit compares deterministic numerics and mesh hashes; actual runs receive unique IDs and UTC timestamps, while observation/descriptor IDs are content-derived and runs bind the exact observation hash. Runtime is not measured. PLY colors mean registered-observation-supported (cyan) versus prior-only (gray), never directly measured geometry.

Existing `Sources/Scanning/ScanCaptureContracts.swift` is DEBUG-only ephemeral evidence, not an archive format. `ScanFrameMetadata` carries monotonic timestamp (no epoch), RGB/depth/mask sizes, rotations, RGB-pixel pinhole fx/fy/cx/cy, normalized RGB landmarks, and camera position/forward; a pair holds front/side frames and borrowed depth/confidence/mask planes. Cleanup is lexical: planes are borrowed only during `withPlanes` and must not be retained across an async boundary. The contract does not define an asset/source hash, canonical metric point cloud, explicit scale estimate/status, confidence semantics for fit, world/canonical transform, calibration-validity result, registered-point correspondence identity, or persistent region support; pair acceptance is not registration or calibration validation. Thus missing calibration/registration is represented as unknown/unregistered and the harness only uses labeled synthetic metadata.

## Licensing and go/no-go

- **Authorized asset:** MakeHuman Community states its core graphics assets are CC0; the checked-in provenance pins the base OBJ commit and SHA, excludes MakeHuman software, and identifies the converted body as CC0. Local asset license and notice are authoritative for this payload. Source code licenses are distinct (MakeHuman AGPL; converter is first-party standard-library code).
- **SMPL / SMPL-X / STAR:** Official model/software terms grant personal, non-transferable, non-commercial academic research/education/artistic use; commercial products/services and commercial-purpose artifacts are prohibited. Terms cover model/software data (SMPL-X expressly includes meshes, blend weights, blend shapes, textures, scripts and animations); STAR likewise covers model assets/software. Distribution to third parties is prohibited without written permission. SMPL additionally prohibits use to train algorithms intended for commercial use; SMPL-X and STAR list restrictions on commercial-use training. Those licenses do not establish rights to train on arbitrary underlying or evaluation datasets, commercial use/redistribution of predictions or outputs, or deployment. Those separate rights remain unresolved; no weights, priors, datasets, or terms were downloaded or accepted. Official pages: [SMPL](https://smpl.is.tue.mpg.de/modellicense.html), [SMPL-X](https://smpl-x.is.tuebingen.mpg.de/modellicense.html), [STAR](https://star.is.tue.mpg.de/license.html).
- **GHUM:** The official Google Research release README describes trained models, priors, and scan datasets, and links model downloads through a request form. No separate permission terms were verified for code, weights, priors, data, training, evaluation, outputs, commercial use, redistribution, or deployment. No access request, download, or terms acceptance was made. [Official release](https://github.com/google-research/google-research/blob/master/ghum/README.md) · [GHUM project](https://ghum.is.tue.mpg.de/).
- **Other alternatives:** no statistical alternative with fully reviewed rights for code + weights/priors + training/evaluation data + outputs + commercial deployment/redistribution was established. No restricted material was obtained.

**Statistical model stage: BLOCKED_LICENSE_REVIEW. Production go/no-go: NO-GO for personal scan admission, personalized completion, confidence/fit claims, or commercial deployment.** The procedural synthetic evidence is not trained, calibrated for actual capture, a real-registration solution, or a personal-avatar system. Continue only after a separate rights review and real-device registration/scale/calibration validation; this harness deliberately does not imply either is done.

## Executed software evidence

Executed on this isolated candidate with CPython 3.11 and the pinned requirements:

```
python -m unittest discover -s Tools/AvatarCompletionPrototype -p test_run.py -v
python Tools/AvatarCompletionPrototype/run.py --output /tmp/onyou-next-evidence/avatar
```

Seven tests passed. All eleven scenarios executed, with exact repeated numerics and PLY hashes. The combined command took 49.83 seconds; this is an offline matrix, not an interactive latency claim. Each PLY preserves the authored body's 13,380 vertices and 26,756 triangles. JSON, topology, coordinates, support and output hashes were admitted before output.

| Synthetic case | Withheld vertices | Fitted withheld RMS distance (mm) | Neutral withheld RMS distance (mm) |
| --- | ---: | ---: | ---: |
| Sparse + noise + occlusion | 12,685 | 0.158 | 17.894 |
| Out-of-family local shape | 2,676 | 6.003 | 18.845 |

Invalid-registration and unknown-scale cases abstained. The near-zero errors in other noiseless cases only recover the very same authored axis-scale family used to create those targets; they establish no human reconstruction accuracy. Spatial masks are explicit synthetic halfspaces (`z < -0.025 m` rear subset, `y < 0.48 m` lower subset), not a camera visibility model or proof of regional capture coverage. Regional support is not calibrated hidden-shape uncertainty.
