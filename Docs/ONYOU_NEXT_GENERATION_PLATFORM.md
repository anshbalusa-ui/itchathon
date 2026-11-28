# On You — next-generation platform candidate

Development record, 2026-11-28. Unreleased review candidate; no physical-fit, manufacturing or human-reconstruction certification.

## Refreshed repository and integration ancestry

All three pre-existing local worktrees were clean and remain separate. Refreshed all remote branches and open/merged PRs, reviewed actual ancestry and the complete unique consumer delta. No newer teammate implementation of simulation, publication or completion was found.

- Main: `b3e0397eb6ac1ce8ab13b84e00a645e1a49a6e8c`.
- Shared foundation #30: `075db5abdaef95a0ae0fd9adee67c8bee16b1f7f`.
- Studio foundation #32: `3c8f6808d0c5a5b13e49cfbf3f08253eba39cd3f`.
- Parametric Studio #33, immediate base: `992b61639dd4152b73062bdcd03757468362aaf7`.
- Consumer hardening #31: `4a8efc362e89995cf898e2945fa83ae547200dca`; unique implementation commit `7ff722599ef03fedc61168de644d06fe8c4f3deb`, followed by its delivery receipt commit.

Created isolated `integration/onyou-unified-platform` from #33 and locally incorporated #31 with shared #30 ancestry preserved once. The only documentation overlap is the roadmap; it retains completed Goal 1 and Goal 2/3 status instead of restoring the historical “Goal 2 next” instruction. No GitHub PR was merged, closed or retargeted. Older smooth-avatar experiments and unrelated work were not imported.

The integration checkpoint has #33 as its single parent, with #31's two original commits recorded in provenance footers. It contains the reviewed unique delta, not a merge parent or a second copy of #30.

Integration checkpoint: `42f156e08bf2eb4738828e0f0ca9646a87b96fd7`. Implementation checkpoint: `ca32755467072c527ed9e058626b1a9cc205f408`. Publication refresh found the same main and #30–33 heads; no new teammate work or newer merged dependency. The review base is #33, which is stacked on #32 then #30. #31 is a parallel #30-dependent review whose unique delta is already present in this candidate; reconcile that equivalent delta when advancing the review stack, rather than applying it twice.

## Existing product preserved

Stationary capture, native generation/lifecycle fences, protected avatar/closet storage, original illustrative try-on, Studio project lifecycle, authoritative Goal 3 patterns, explicit grading, immutable history and bounded package IO remain authoritative. Original human assets, licensing, privacy declarations and native module/scheme `FitCheck` remain intact. Historical receipts stay in their original documents and are not new-candidate evidence.

## Workstream outcomes

| Workstream | Status | Boundary |
| --- | --- | --- |
| A · Unified candidate | **Implemented and verified** | #31 lifecycle changes plus #33 Studio, no native rewrite. |
| B · Solver inputs and contact component | **Implemented and verified** | Five panels, 15 seams, material provenance, one rigid CCD experiment. Sewn cloth dynamics are **blocked** on a suitable solver and calibrated fabric/construction inputs. |
| C · Local brand connection | **Implemented and verified** | Actual Studio download → iOS simulator admission, render and reopen. Local illustrative references only. |
| D · Avatar evidence and procedural baseline | **Implemented and verified** | Synthetic partial observations, registered fitting, withheld evaluation and support visualization. Statistical model stage **blocked** on rights and data; production admission is no-go. |
| Stretch · Fabric layout | **Implemented and verified** | Bounded full-piece experiments only; not production marker-making or cutting approval. |

## Simulation input and contact experiment

`Studio/src/simulation/mesh-panels.ts` consumes the maintained Goal 3 line/cubic finished seam boundaries, not the cutting allowance polygon or existing decorative 3D shell. `poly2tri` 1.5.0 uses constrained Delaunay triangulation with deterministic interior samples. Cubics are subdivided from their control polygons (0.25 mm flatness criterion); chord, edge length, winding, manifoldness, triangle quality and resource limits reject unsupported panels. Coordinates remain rest-space meters in the +X-right/+Y-up pattern frame, with +Z normals. The CLI also emits one inspectable OBJ per panel. Stable sample/edge/piece IDs recover each boundary; material group, authored grain, folds, cuts and notches are preserved.

`simulation/index.ts` consumes all 15 authored seam correspondences. Arc-length samples reference actual boundary segments by IDs and interpolation weights. Opposed sides traverse oppositely; ease/neckband ratios remain explicit, with authored tolerance plus at most 0.5 mm discretization allowance. Neckband fold is an internal assembly line, not simulated extra geometry. For the checked default input the largest absolute discrete ratio residual was **0.0849 mm**. These are assembly-ready references, not welded seams.

Shared `MaterialRevision`, `SimulationInput`, `SimulationRun` and `SimulationResult` schemas bind garment/specification/size/pattern/model/material/generator/solver revisions and RFC 8785 hashes. The authored experimental density/thickness/tensile/shear/bending/damping/friction numbers are not calibrated and are **not consumed by this contact adapter**. Unknown mechanics stay null, not zero. Invalid input cannot replace prior outputs; failed runs have no result geometry. Studio regenerates the admitted source and checks result identity, topology and rigid displacement before rendering; a draft, size or reference change invalidates the association. Original illustration, camera and project data are retained.

Primary candidate: **IPC Toolkit 1.3.1**, reviewed MIT release and pinned CPython 3.11 macOS x86_64 wheel. `Tools/GarmentSimulationFeasibility/LICENSE_REVIEW.txt` records the exact wheel digest, Python/C++ dependency rights, platform constraints, alternatives and redistribution caveats. CLO and Browzwear were evaluated from official docs only; no commercial SDK access, account, agreements or redistribution grant was obtained. PhysX was not installed. No solver or licensed asset binary is redistributed by this work.

Executed `node --import tsx scripts/simulation_input.ts /tmp/onyou-next-evidence/ipc-input` from Studio, then `python Tools/GarmentSimulationFeasibility/run.py --input …/simulation-input.json --output …/ipc-result.json` in the pinned research environment. At **40 mm** target resolution: actual front panel **1,866 vertices / 3,599 triangles**, authored reference **13,380 / 26,756**, Fit Model A / `authored-standing-v1`. Right-handed world meters, Y-up/front +Z. Centered at authoring torso height; swept from +Z to −Z with 20 mm end clearances and 1 mm minimum separation. HASH_GRID candidates, Tight Inclusion CCD (tolerance 1e−6 m, at most 100,000 iterations, one worker, conservative rescaling 0.8). No gravity, time integration, seam solve, self-contact or deformable constitutive model.

The backend found contact on the full sweep and verified the returned conservative prefix `α=0.38458251953125` collision-free under its declared numerical model. Rest-edge lengths and triangle topology were preserved; Python emitted the actual translated panel and TypeScript admitted it. Geometry SHA-256 over canonical result geometry: `9f3a17a7123d3109d208ff7d54ff40c69c1266cd4e0d2282afbe40e93e0eda61`, identical on repeat. Actual CLI run durations: 18.426 s and 14.871 s. A deliberately altered input digest returned exit 2 and left both previous outputs byte-identical. This is not exact time of impact, a draped shirt or a fit result.

The production-browser journey downloaded a real saved input, ran that same Python executable, imported actual output files, changed rendered pixels on the same canvas, rejected a failed run, toggled the original preview and rejected stale draft geometry after a measurement edit. The initial identity-only stale check was insufficient before saving; the corrected check binds authoring content as well. No live simulation button or sizing/pressure claim.

## Studio-to-native publication

**Consumer preview** exports only the approved saved revision/size, public brand/product/size IDs and names, rights declaration and timestamp, visible geometry/color, provenanced template source, exact nonpersonal reference and limits. No pattern, grades, full specification, other sizes, revision history, body scan or proprietary input. The publisher must declare permissions; CC0 refers to the original authored template/reference only, not a brand's design.

`PublishedGarmentPackage` v1 admits `onyou-mesh-v1` only: right-handed meters, +Y up, +Z front, CCW, high-shoulder origin and declared rigid column-major placement. Mesh bytes, canonical Float32 surface, exact reference body and shorts have separate SHA-256 checks. Canonical surfaces encode LE positions/indices and normalize Float32 signed zero; exact UTF-8 geometry digest also covers normals. 8 MiB envelope/3 MiB mesh, 50,000 vertices/300,000 indices, strict keys and finite bounded/manifold/wound triangles. Hashes verify integrity, not publisher authorship. No external URLs, scripts, inward file paths or network fetch are accepted.

`Sources/BrandGarments/` adds a distinct native **Closet → Published garments** path and bounded protected local store. It stages verified package bytes, atomically updates its own index, and rechecks stored bytes and reference geometry on reopen. A new publication has a separate consumer-local ID; a duplicate is idempotent only with exact bytes. Failed imports do not overwrite a prior publication. The camera-scanned closet and saved-avatar stores are not migrated or written. SceneKit renders the imported mesh with the existing authored body/shorts data, not a replacement shirt; no garment scaling. Personal placement and experimental-simulation publication are deliberately unsupported.

Runtime proof: Browser edited body length to 74 cm, added `Roomy` with +4 cm chest grade, saved revision `93809b18-23b8-4a13-8486-a4102603dbb1`, and downloaded A/B publications with the same size `37aea41a-226e-4583-a933-3e7959f281a7`. Both rendered on iPhone 17/iOS 26.5 simulator and reopen preserved identity. **2,620 vertices / 12,150 indices**, exact mesh digest `0281e60e9531edde15fd7c2a0b92baa6481ae18a4a916820d1dcbb8aaf0d8e05`, canonical surface `29f279e2ea7c259090a1d06451c89c0274385e8d25c9d6e0f559a91a7ce5843b`. Inspectable native screenshots exist under `native-transfer-A-attachments/` and `native-transfer-B-attachments/` in the evidence directory. Fit Model B shows an illustrative hem intersection; no physical claim. A tampered replacement was rejected and the original reopened with its previous digest. The narrow screen was improved by giving the rendered scene dedicated space and putting exact provenance under a disclosure.

Automation staged the actual downloaded file in the dedicated simulator's Documents inbox and used the Debug transfer control, which calls the same admission and persistence path as the Files picker. It did not exercise the system Files picker or AirDrop itself. The shared deterministic fixture comes from the same Studio producer and is consumed by both test stacks; no synthetic JSON was substituted for the live browser transfer.

## Nonpersonal avatar completion

`Tools/AvatarCompletionPrototype/` pins the existing CC0 authored body, separately creates partial observations and withheld truth, validates calibration/scale/registration, and fits a bounded axis-scale **procedural** reference only to available registered samples. JSON and PLY outputs separate registered support, weak/prior/unknown evidence and preserve mesh lineage. This is not a learned prior or a method for obtaining real scan correspondences. The old DEBUG capture planes are borrowed ephemeral evidence and not retrospectively promoted to calibrated or retained observations.

Seven tests and 11 executable scenarios passed, with repeatable output hashes. In sparse + noise + occlusion, withheld RMS was **0.158 mm** against the same-family synthetic truth (neutral **17.894 mm**); for out-of-family local shape, **6.003 mm** (neutral **18.845 mm**). Unsupported registration and unknown scale abstained. Same-family near-zero errors establish no human accuracy. The module README records exact masks, commands, truth constraints and numerical limitations.

**Rights:** SMPL, SMPL-X and STAR published model/data grants do not cover this commercial evaluation or deployment; GHUM links gated access and no separate complete commercial rights were verified. No downloads or accounts. Verify code, weights, priors, training/evaluation data, outputs, redistribution and deployment separately with owners before any statistical stage. Production remains no-go pending rights, calibrated visibility/registration evidence and independent subject/accuracy/bias/privacy validation. No personal scans, admission changes or added retention.

## Bounded fabric-layout experiment

`Studio/src/patterns/marker.ts` and `scripts/marker_layout.ts` use existing exact revision/size cutting polygons. One material at a time; named orders and per-piece quantities, originally mirrored sleeves unchanged, no new reflection, directed grain along fabric, proper 90° rotation for rib. The neckband's internal assembly fold is shown; cut-on-fold is rejected. A deterministic first-fit decreasing-length shelf algorithm places actual polygons; a separate validation pass checks rigid transforms, exact quantities/width/material, and conservative rectangle separation for the requested gap. It does not search interlocking concavities. Bounds: 120 pieces per material, 12 order lines, 0.1–4 m usable width. Incomplete layouts explicitly list unplaced pieces. JSON measures polygon area; SVG uses physical mm, actual boundaries, grain and internal fold lines.

`npm run marker -- --authored-example /tmp/onyou-next-evidence/marker-layout`: 2 Base + 2 Roomy, 12 mm spacing. Compared with validated one-piece-per-lane source-order placement on the same widths and quantities:

| Material | Width m | Placed / needed | Used length m | Baseline length m | Geometric utilization | Baseline utilization |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Main | 1.45 | 16 / 16 | 3.832 | 8.180 | 72.67% | 34.04% |
| Rib | 0.45 | 4 / 4 | 0.406 | 1.658 | 57.78% | 14.13% |

These figures describe only this authored geometric case against a deliberately simple valid baseline; not measured fabric consumption, optimality or savings versus factory software. Manufactured material, defects, shrinkage, grain tolerance, multiple plies, production cut semantics and samples remain external. No proprietary Opticut examples were used.

The authoring-package CLI path reproduced the example JSON and SVG byte-for-byte from an exported project and its exact revision order. At 0.10 m usable main width it reported all 16 pieces unplaced, returned exit 2 and emitted no cutting SVG.

## Execution receipts

Evidence under `/tmp/onyou-next-evidence/`; generated experiments, downloads and screenshots are not committed.

- **Integration checkpoint `42f156e…`:** lockfile install, TypeScript and production build passed; 30 Studio tests, 10 production-browser journeys and 23 relevant unsigned Debug simulator lifecycle/store/UI cases passed. The native source fingerprint `13e16477fda0a956ae5a4c1434190100681541ada01646330eb5fbd799eb3878` was unchanged during execution. Results: `checkpoint-native/Integrated.xcresult` and `checkpoint-browser/`.
- **Final Studio source:** `npm ci --ignore-scripts --no-fund --no-audit`, `npm run typecheck`, `npm test`: **44 passed, 0 failed/skipped**; `npm run build` passed; `ONYOU_RESEARCH_PYTHON=… npm run test:browser -- --workers=2`: **13 passed**, actual WebGL, IndexedDB, publication downloads, and offline result import/stale checks. `final-studio-browser/`. Existing chunk warning retained: JS **1,104.20 kB** minified, **308.44 kB** gzip. New numerical cases check actual panel boundaries, seam samples, material/provenance, publication hashes and cutting-polygon placement.
- **Final native Debug source:** `xcodebuild build-for-testing` and targeted `test-without-building` on the isolated iPhone 17 simulator: **6 admission/hash/geometry/atomic-store tests**, **2 actual transferred-file UI journeys** (open/reopen and reject/preserve), **3 existing avatar and closet persistence regressions**, all passed. `NativeBoundedTransfer.xcresult`, `NativeBoundedInvalid-isolated.xcresult`, `NativeExistingStores.xcresult`. Initial combined run exceeded its deadline after the positive tests; the isolated rejection test passed. No signing/provisioning changes or physical-device testing.
- **Native Release/resources:** unsigned x86_64 simulator `xcodebuild build -configuration Release -destination 'platform=iOS Simulator,id=684447AC-86AB-4DC1-BD29-9E670312746E' ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO` passed. The compiled Release binary has no Debug transfer identifier; publication/legacy test fixtures are Debug-only. Both bundles retain the unchanged authored reference and privacy manifest `e3857140abc4b5bb577c5cfeccaab0c2d3ce5133cd8ca8779598ed559b8e2001`. Generic dual-architecture Release exceeded the first deadline; an explicit architecture flag with an architecture-implying destination was rejected by Xcode before the successful scoped build. No signed device/archive build.
- **Research:** pinned Python `unittest discover -s Tools/AvatarCompletionPrototype -p test_run.py -v` and `run.py --output …/avatar`; 7 tests and 11 authored scenarios, not personal fitting. IPC command above, repeat and invalid-input checks, `ipc-input/`, `ipc-result*.json`.
- **Resources:** authored consumer packages were ~368 kB, simulation input 4,576,860 bytes / result 443,791 bytes at the checked resolution. Panel/record/mesh bounds and exact identity admission apply before display. Native renderer owns separate mesh resources; Studio retains the scene and disposes replaced component GPU geometry. Numerical checks are on these bounded workloads, not interactive performance claims.
- **Failures resolved during implementation:** rejected TypeScript/schema shape defects, Playwright JSON loading and noncanonical double-byte assertions, early panel resolution/quality rejection, IPC callback deadlock, stale unsaved-design result, and native compile/UI issues. Corrected checks used real geometry/files, not mocked success. No reported pass is transferred from those failed attempts.

## Next gates

1. **Goal 5 first:** agree on the existing T-shirt's seam/cap/neckband construction with a designer. Select one commercially authorized sewn-cloth solver (or vendor pilot) with documented material, seam and contact support. Measure one fabric's stretch/shear/bending/thickness; execute a bounded elastic panel/seam coupon then one sewn size on the exact authored reference. Admission requires deformation/contact/repeatability evidence and explicit experimental status. Establish physical validation separately before any fit claim.
2. **Goal 4 in parallel only after rights:** secure written commercial use/output rights and nonpersonal or properly authorized calibrated evidence. Validate visibility, pose/scale/registration and abstention before a licensed shape-prior comparison. Keep scan acceptance unchanged.
3. **Goal 6 next gate:** actual Files/device compatibility plus a validated pose-and-scale/placement contract, without altering imported garment dimensions; publisher trust/version/revocation before any commercial distribution. No marketplace, backend or deployed service introduced.
