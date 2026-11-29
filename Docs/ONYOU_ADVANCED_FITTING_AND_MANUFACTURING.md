# On You — advanced fitting and manufacturing

Unreleased, local-first review candidate. Product **On You**, brand workspace **On You Studio**, native module **FitCheck**. An authored preview, an offline numerical experiment and a validated physical fit are different results. This candidate does not establish the last of these.

## Repository baseline and preserved work

Fetched all origin heads, queried open/merged PRs, compared actual branch ancestry and reviewed recent Aashutosh commits before editing. The isolated branch `feature/onyou-advanced-fitting-manufacturing` starts at `b43e390280a20b4e4d776f36e79b950c85bfaada` (`integration/onyou-unified-platform`, [draft #34](https://github.com/anshbalusa-ui/itchathon/pull/34)). It was nine ahead and zero behind main. The scanner and affected tests on #31 and integration checkpoint `42f156e08bf2eb4738828e0f0ca9646a87b96fd7` had no source diff in the compared scope; the unique implementation was already integrated, not reapplied.

| Ref | Refreshed head | Disposition |
| --- | --- | --- |
| `main` | `b3e0397eb6ac1ce8ab13b84e00a645e1a49a6e8c` | Aashutosh's latest camera-guided body and garment scan changes; retained |
| [#30](https://github.com/anshbalusa-ui/itchathon/pull/30), foundation | `075db5abdaef95a0ae0fd9adee67c8bee16b1f7f` | Open draft; ancestor |
| [#31](https://github.com/anshbalusa-ui/itchathon/pull/31), consumer hardening | `4a8efc362e89995cf898e2945fa83ae547200dca` | Parallel open draft; unique delta already in #34 |
| [#32](https://github.com/anshbalusa-ui/itchathon/pull/32), Studio | `3c8f6808d0c5a5b13e49cfbf3f08253eba39cd3f` | Open draft; ancestor |
| [#33](https://github.com/anshbalusa-ui/itchathon/pull/33), garment development | `992b61639dd4152b73062bdcd03757468362aaf7` | Open draft; ancestor and immediate #34 review base |
| [#34](https://github.com/anshbalusa-ui/itchathon/pull/34), unified | `b43e390280a20b4e4d776f36e79b950c85bfaada` | Open draft; chosen base |

The release-candidate refresh on 2026-11-29 09:30 UTC found the same heads, no newer relevant teammate push and #34 still open. Review the dedicated branch against `integration/onyou-unified-platform`; dependency order is #30 → #32 → #33 → #34 → this candidate. #31 is parallel and must not be merged on top merely to duplicate its integrated changes.

No scanner, normalizer, saved-avatar/closet storage, legacy illustrative try-on, template or grader was rebuilt. The existing Studio project repository, V1/V2 packages, immutable revisions, fitted references, authoritative five-piece patterns, IPC rigid result, local publication schema, statistical research harness and original marker heuristic remain in use. Historical evidence stays in the [unified record](ONYOU_NEXT_GENERATION_PLATFORM.md), not attributed to this branch.

## A. Deformable cloth and sewing

`Tools/GarmentSimulationFeasibility/cloth.py` runs pinned **MuJoCo 3.3.7** locally, separately from IPC. Its two admitted fixtures use native finite-element stretch, gravity, dynamic contact with a plane, and point equalities for the clamp. Bending is enabled for the rectangular coupon. The stitched case uses the actual front/back rest meshes and one complete, aligned, equal-length right side seam. The existing normalized-arclength samples are checked against their exact edges and interpolation; the adapter connects corresponding nodes without welding, new triangles, nearest-neighbour snapping, or scaling. It reports final and peak stitch gap. Opposed orientation reverses the target chain before the exact pair check. Seam ratios other than 1 are not supported by this adapter.

The pinned [fixture profile](../Shared/Contracts/cloth-fixture-profile-v1.json) specifies SI material, gravity, clamp, contact radius, friction, solvers and acceptance limits. Material values are synthetic. A different, measured textile input schema is provided as an evidence format only, not an implicit calibration path. The previous `MaterialRevision` is preserved in the selected snapshot for traceability and is not reinterpreted as this solver's stiffness or damping.

**Full T-shirt: blocked at assembly preflight.** The preflight consumed all five source pieces and fifteen seams for the authored standing reference. Four cap-ease and four neckband-stretch joins cannot use exact node coincidence; the fixture also lacks a folded-neck assembly, safe multi-panel/self-contact and triangle-body collision validation. It emitted unsupported status and no mesh. No complete garment integration or fit claim. See [runner, material, licensing and failure details](../Tools/GarmentSimulationFeasibility/README.md).

Measured on macOS x86_64, Python 3.11, on an authored base size. Movement is distance from the initial fixture placement. Edge ratios compare to rest geometry, not measured textile strain. Penetration includes the solver's 1.5 mm collision radius; none of these sampled midsurfaces crossed the plane. Step maxima are discrete sample metrics, not continuous collision certification.

| Case | Vertices / triangles | Timestep | Maximum movement | Final edge ratios | Peak plane penetration | Final / peak stitch gap | Measured run |
| --- | ---: | ---: | ---: | --- | ---: | ---: | ---: |
| Rectangular coupon | 81 / 128 | 100 µs | 249.487 mm | 0.96476–1.06858 | 1.2062 mm | — | 0.959 s |
| Right side stitch, 60 mm panel target | 721 / 1,298 | 50 µs | 231.500 mm | 0.92854–1.13374 | 1.3472 mm | 0.1328 / 0.1359 mm | 9.132 s |
| Right side stitch, 80 mm panel target | 446 / 764 | 50 µs | 227.249 mm | 0.94941–1.10034 | 1.3428 mm | 0.0637 / 0.0673 mm | 5.729 s |

Default coupon and 60 mm stitch repeat exactly in geometry SHA-256 and diagnostics on this workstation. Coupon half-timestep changed maximum movement by 0.0693 mm; 12 rather than 8 divisions per axis changed it by 1.2584 mm. On the 80 mm stitch mesh, half-timestep changed it by 0.0732 mm; switching from 60 to 80 mm mesh at 50 µs changed it by 4.2510 mm. These fixed-horizon comparisons do not establish convergence or accuracy on fabric. Solver mesh digests (coupon/stitch): `5f3621a4786387c699f2ea1011c8f597376ff9dbc748272ab7ac37604f37d5f7` and `a7fd0dd443d117407bc8ec3f3d6a6d774e80df77fc45a6dc8b5a50e8b50236d0`.

On the checked code a 60 mm / 100 µs stitched run exited 2 at step 2098 (speed 10.6364 m/s exceeded the 10 m/s gate); the record had no renderable geometry, geometry hash or completed-run diagnostics. A negative input areal density exited 2 before integration and left a prior output unchanged. The browser also ran the five-piece preflight and verified it could not replace the rendered stitched artifact. The failing cases did not widen the numerical gates.

Studio uses distinct result checks for IPC, coupon and stitched panels. It regenerates the saved pattern/mesh/size/model/material snapshot, verifies source/profile/geometry/artifact digests, and checks preserved topology, visible deformation, final edge and triangle ratios, clamp, sampled-seam and plane residuals. The runner reports peak diagnostics; Studio verifies their bounds and consistency with the final mesh, not the entire history or authenticity of an unsigned run. Stale draft observations are hidden; stale saved files and failed/unsupported runs are refused. In the existing Three.js canvas, the bench replaces the mannequin for the deformable cases, while IPC retains the reference body. Nothing is saved back into garment geometry or included in a public package.

## B. Published garment compatibility

Native `PublishedPreviewTarget` distinguishes authored references, nonpersonal test fixtures, captured files, procedural illustrations and statistical completion. It binds target ID and verified geometry identity, unit/scale status, pose, registered frame/axes, high-shoulder anchor/provenance, supported region and explicit abstention reasons. Authored A/B and their existing exact package pose/version are still the only consumer targets. Both preserve the published high-shoulder transform rules and geometry hashes.

`RigidGarmentPlacement` admits a finite, near-orthonormal, right-handed basis, then applies rotation and translation only to the SceneKit node. Canonical mesh positions, indices and package bytes remain unchanged. Nonpersonal truth is checked by rotating/offsetting an existing CC0 authored body and comparing placement of real imported garment vertices and independent pair lengths. An anchor outside admitted target bounds, reflected orientation, unverified scale, missing landmarks, unsupported pose/geometry/category and corrupted geometry abstain. This is not a collision assessment: the authored shell may intersect the reference, and neither bounding checks nor intersections measure tightness.

**Closet → Published garments** shows exact size and publication/source identity, the supported authored reference and why personal preview is unavailable. It reads the existing store metadata without opening extra personal files, inferring anatomical directions from axes, treating a recorded height as calibrated scale, retaining capture data, or writing to that store. An admitted saved depth-scale estimate is explicitly unverified for placement. A valid capture needs a versioned, hash-bound anatomical frame, independent metric scale evidence, registered standing pose and shoulder/upper-torso support before personal placement can be considered.

The production Files picker was exercised on an isolated iPhone 17 simulator using two untouched Studio downloads. Cancellation returned without a record or an error. First import rendered, duplicate import retained one record, invalid JSON was refused, a new revision under the same product/size imported as a second publication, and both reopened after app termination and launch. Hashes of the stored package files match the exact downloads. Synthetic avatar and scanned-garment fixtures remained available; no personal store was populated. The existing scope-aware URL access/admission path was executed, not a Debug transfer button. This does not characterize grant behavior across every file provider.

## C. Manufacturing workspace

Open an acknowledged project, choose **Manufacturing** and select a saved parametric garment revision (including historical revisions). Draft design changes and research meshes are excluded. Enter whole per-size quantities (zero explicitly omits a size), separate usable main/rib widths, and spacing. Select one material at a time. The same order drives the other group independently. The form derives garment and cut-piece counts before generating, rejects resource-exhausting orders, and uses meters internally. Limits are 120 required pieces per material, 12 order lines in the CLI contract, 0.10–4.00 m usable width and 0–0.10 m spacing. Studio currently supports up to eight sizes.

The position canvas shows the real cutting polygons, size colors/labels, piece details, directed grain and internal neckband fold. Zoom, pointer/keyboard pan and Fit layout do not change output geometry. The original length-first shelves and bounded width-first ordering are both validated before choosing the best piece count/length; tied layouts keep the original. The single-lane baseline uses the same material, dimensions, legal transforms and order. Independent validation checks source polygon translation/proper rotation, grain and fold lines, width, identities, complete counts and actual bounding separation; that conservative test suffices for the specified Euclidean separation and leaves concave gaps unused.

Review placed polygon area divided by usable width times used length, as well as actual lengths, counts and baseline differences. Incomplete results list unplaced pieces and export diagnostic JSON only. Complete experimental JSON and SVG bind the project/garment, size order, material, generator/pattern revisions, layout method, width/gap, geometry, metrics and limitations. SVG `viewBox` numerical units equal millimeters; check the downstream print/import scaling. Marker orders are session-local and separate from saved design revisions. Export them before leaving the project. No authoring pattern/marker information is placed in the consumer package.

| Authored software run | Placed / required | Marker length | Placed polygon area | Available area | Geometric utilization | Single-lane length / utilization |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Designer journey, 1 Base + 2 Roomy, main 1.30 m, gap 12 mm | 12 / 12 | 2.808 m | 3.045 m² | 3.650 m² | 83.40% | 6.132 m / 38.19% |
| Alternate geometry, 2 Base + 3 Roomy, main 2.00 m, gap 12 mm | 20 / 20 | 3.620 m | 4.681 m² | 7.240 m² | 64.65% | 9.028 m / 25.92% |

In the second fixture, Roomy is explicitly 58 cm long, 73 cm flat chest and 18 cm sleeve. Width-first lowered length from 3.792 m to 3.620 m with the same 20 polygons and independent geometry verification. The first fixture selected the retained length-first strategy. Neither result measures consumption or universal savings.

Provisional full-piece authored T-shirts only. For factory evaluation, obtain actual usable fabric width/selvage, nap/direction/stretch and shrinkage rules, pattern match, defects, ply setup, cut-on-fold semantics, marks/notches, machine spacing and margins, operator approval and more categories as needed. Ben's examples supplied product context, not geometry, measurements, inputs or output assets. No factory/cutter/DXF or purchasing claim.

## D. Statistical completion

**Blocked**, independently of A/B/C. No authorized statistical weights, priors or suitable calibrated evaluation evidence were found. The existing procedurally fitted CC0 reference remains a separate authored baseline, not observed/anatomical truth. [Rights and evidence audit](../Tools/AvatarCompletionPrototype/README.md) records official SMPL, SMPL-X, STAR, GHUM/GHUML and CAESAR/HumanShape routes. Owners must clear versioned code, weights/priors, training/evaluation corpus, commercial research, derived outputs, deployment and redistribution in writing. Separate consent/privacy review must authorize any future human observation use, exact retention and deletion. No request, acquisition, vendor acceptance, dataset scraping or capture retention was performed. No production scan gates or raw-data lifecycle changed.

## E. Local demonstration and pilot

Follow the [operator guide](../Studio/README.md). The authored browser journey edited a T-shirt to 74 cm length, added `Roomy` with +4 cm chest grade, inspected patterns, rendered WebGL, compared revisions, generated the 1 Base + 2 Roomy main marker above, downloaded the private report, and approved/exported the exact same revision and Roomy size. Fit Model B's export retained the same garment mesh bytes. The subsequent Fit Model A export changed the actual length to 76 cm and required new approval. The separate manufacturing journey exercised rib at 45 cm, changed widths, inspected an incomplete layout and parsed the actual JSON and 1:1 SVG exports. The separate 60 mm default Base-size research journey produced and inspected the actual coupon and stitched result.

Founder-run local pilot only: choose a partner-authorized, non-sensitive test design, agree POM/size/finish definitions, measure workflow success on edit/grade/revision, compare marker usability against a manual reference, run an export/reopen and verify scale. Record usability failures and validate actual fabric and a designer-approved physical sample independently. Ask whether the partner would use the workflow again; do not claim reduced sampling, sales, savings or industrial approval. Browser profile data is not a vault or backup. Keep `.onyou.json` backups and research/marker output under the partner's control; share only explicitly approved assets. No automatic uploads, analytics, new accounts, hosting or partner contact.

## Software verification receipts

- **Studio, Node 22.21.1 / npm 10.9.4, Vite 7.2.2:** lockfile install, `npm run typecheck`, `npm test` **46 passed**, production build and `npm run test:browser` **15 passed, 0 skipped**, including IPC and MuJoCo with `ONYOU_RESEARCH_PYTHON`. After the final marker-label and scene-evidence refinement, typecheck/build and the five affected manufacturing/publication/simulation browser journeys passed again. The first browser run exposed an exact selector that did not match a wrapped `<select>`; the corrected production journey does its real actions. Inspected the actual marker, garment and deformed WebGL views.
- **Bundle:** initial entry JavaScript went from 1,104.20 kB (308.44 kB gzip) on the unified base to 493.68 kB (146.62 kB gzip). Three.js preview/shared geometry is a 509.56 kB deferred chunk (134.05 kB gzip); Vite still warns above 500 kB. Viewer, publication, manufacturing and research are on demand. First-design load still needs the viewer in split/3D mode. No claim about network/device speed.
- **FitCheck, Xcode 26.5 (17F42), iOS 26.5 x86_64:** `build-for-testing` succeeded; 51 targeted tests passed (published package geometry/admission/storage, scanner coordinator, avatar store, closet, try-on scene and privacy manifest). Two targeted UI cases passed: production Files cancel/import/duplicate/invalid/revision/persistence and unsupported scanner entry twice with the same isolated avatar. The first Files attempt tapped the label, not its tappable document icon; the corrected test uses the real provider cell. Debug and Release simulator builds succeeded. Privacy manifests match and declare no tracking or collected data types. Maintained reference assets are present in both builds; synthetic try-on fixtures, golden publications and the Debug transfer route are absent from Release.
- **Research:** existing avatar harness `unittest` seven passed and offline authored `run.py` 11 scenarios reproduced their numerical/geometry repeats, including abstention on invalid registration and unknown scale. No statistical model was run. Cloth default repeats, sensitivity and negative cases are recorded above; no physical data was used.

Both transferred files are meters, right-handed Y-up/front +Z, Fit Model A `2c2b9358-8c8c-5146-829e-6d9415e86969`, `authored-standing-v1`. Product `b8fea15c-a0c1-42c6-bf9a-07bd222b9769`; Roomy size `1a05fae4-3abc-4d9e-a32f-c1e473893c79`.

| Publication ID | Garment revision | Geometry-JSON SHA-256 | Canonical surface SHA-256 |
| --- | --- | --- | --- |
| `b597b8cd-c038-4f65-967e-c8c229372e38` | `010d8952-9ca0-45f5-ac72-0836d897a69c` | `0281e60e9531edde15fd7c2a0b92baa6481ae18a4a916820d1dcbb8aaf0d8e05` | `29f279e2ea7c259090a1d06451c89c0274385e8d25c9d6e0f559a91a7ce5843b` |
| `43f8cb54-2513-4516-97b7-80c9bba92a9f` | `b16cc7d8-8d79-4ff9-8d99-692329d6d390` | `2a03743313779e4ae26a23d77c3fd055c3322a58c1052e9560fa052c4fc5634a` | `00f428402c8bc2359c33fd56c97b3f13996340f4c7735817c250dbebe054c5de` |

Reproduce transfer with `Studio/tests/publication.spec.ts` to download both authored package variants. For the simulator journey use a fresh simulator, stage the first/revised downloads as `OnYou-01.onyougarment` and `OnYou-02.onyougarment` through **On My iPhone**, and place invalid JSON at `OnYou-bad.onyougarment`. Pass the expected package IDs/hashes from those downloads as `TEST_RUNNER_ONYOU_EXPECTED_*` using the keys in `UITests/PublishedGarmentUITests.swift`, and run that Files test only. No real or synthetic payloads generated by these runs are committed.

## Track status

| Track | Delivery state | Boundary |
| --- | --- | --- |
| A. Advanced simulation | IMPLEMENTED AND VERIFIED (coupon, stitched side and Studio inspection); BLOCKED (complete T-shirt) | Exact-pair assembly cannot express ease, stretch and folds; no safe multi-panel/body/self contact there. |
| B. Personal compatibility | IMPLEMENTED AND VERIFIED (rigid transform, evidence abstention, authored viewer, Files) | Calibrated personal placement is BLOCKED; nonpersonal fixtures validate mathematics only. |
| C. Manufacturing Studio | IMPLEMENTED AND VERIFIED | Experimental marker geometry and local export only. |
| D. Statistical avatar completion | BLOCKED | Model/data/output rights and consented calibrated evidence not available. |
| E. Product and pilot | IMPLEMENTED AND VERIFIED (local authored workflow) | External designer, sample, hardware and commercial-release gates remain open. |

Inherited limitation: the [largest-accessibility-text Body layout issue](ONYOU_FOUNDATION_CONSOLIDATION.md) remains outside this change and was not re-verified. No physical iPhone, AirDrop, remote document provider, live body reconstruction, actual fabric or partner deployment was tested.

## Physical and external gates

| Area | Needed evidence |
| --- | --- |
| Consumer scanning | Authorized hardware and privacy-reviewed protocol; reconstruction/region coverage, orientation, metric scale and pose repeatability against independent reference |
| Avatar completion/placement | Written rights; calibrated registered visibility/depth/support and consent; held-out uncertainty, abstention and bias evaluation; no inferred surface promoted to capture evidence |
| Textile and sewn garment | One fabric lot measured for dimensional, directional tensile/shear/bending, damping and interface friction evidence; approved seams/ease and sample; same-pose physical drape/fit comparison |
| Manufacturing | Designer/factory drawing and export-scale checks; real cloth defects/selvage/nap/cut semantics; manual baseline and physical yields independently measured |
| Commercial | Founder approval for partner/IP/data handling, support, appropriate distribution rights, release/device checks and bounded claims |

**Next priority:** a controlled designer review of one real T-shirt, including actionable findings on pattern endpoints and mixed-size marker handling. In parallel obtain one measured material lot and benchmark a licensed apparel solver against one sewn sample before expanding full-garment or shopper-fit claims.
