# On You avatar visual quality

The branch is based on prepared-garment [PR #36](https://github.com/anshbalusa-ui/itchathon/pull/36) (`742a851`). Compared with `main` (`7e70cdd`), the previous smooth-avatar work (`3d96b67`, PR #25), and the avatar/reconstruction work in PRs #23, #26, and #29–31. No merge into `main`.

## What changed

- **Production measurement illustration:** The Body tab, measurement editor, and History use the same CC0 MakeHuman body. The source is closed and consistently wound (13,380 vertices, 26,756 triangles); it was not the source of the floating fragments. The old shorts converter clipped an offset shell by height and retained six disconnected pieces from the hands. In the pelvis it also placed a separate shell over the body, allowing the two to cross.
- **Local deformation:** The old torso estimate clipped a convex hull at a fixed X coordinate, and the arm position followed the torso scale at each arm vertex's height. The new kernel measures connected torso sections in meters, uses the actual reference shoulder span, and carries the lower arms together through a monotone shoulder transition. Head and limbs keep height-scaled detail. Corner-angle-weighted normals are rebuilt on the deformed triangles.
- **Welded coverage:** Shorts, body, and seams are one continuous display surface. Only the triangles that cross the waist or hems are cut; the two materials share indices at the borders. A small, tapered depth adjustment gives the shorts a silhouette without overlaying a shell. The underlying asset and its metric landmarks remain unchanged. This coverage is not a garment fit or cloth model.
- **Native viewer:** The viewport uses the device backing scale and retains 4× MSAA. Vertical perspective keeps the axes equally scaled and the camera backs out for narrow viewports based on the orbit bounds. Reference geometry is prepared off the main actor, and the idle viewport redraws as soon as the result is published. Neutral key/fill/rim lighting and a contact shadow replace the old hard directional shadow map. Scan photo materials remain unlit so the captured colors are not relit.

## Matched native captures

The following are snapshots of the running app's production Body viewport on an iPhone 17 simulator, iOS 26.5. Baseline and candidate used a 175 cm example, the same 402 × 520 pt viewport (1,206 × 1,560 px), 33° vertical field of view, and the same camera target, pitch and distance per comparison. Front/side/back use 0°/90°/180° yaw at 3.325 m. Close-up uses 0.27 rad yaw at 1.83 m and a 1.267 m target height. Images below are reduced for display.

| View | Before | After |
| --- | --- | --- |
| Front | ![Before: native front view](AvatarVisualQuality/front-before.jpg) | ![After: native front view](AvatarVisualQuality/front-after.jpg) |
| Side | ![Before: native side view](AvatarVisualQuality/side-before.jpg) | ![After: native side view](AvatarVisualQuality/side-after.jpg) |
| Back | ![Before: native back view](AvatarVisualQuality/back-before.jpg) | ![After: native back view](AvatarVisualQuality/back-after.jpg) |
| Close-up | ![Before: native close-up](AvatarVisualQuality/close-before.jpg) | ![After: native close-up](AvatarVisualQuality/close-after.jpg) |

Also captured: [first app frame before any gesture](AvatarVisualQuality/app-reference-front.jpg), [example at largest text size](AvatarVisualQuality/app-01-example-body.jpg), [a saved 125 cm waist illustration at the same text size](AvatarVisualQuality/app-02-saved-measurement-body.jpg), [textured synthetic USDZ in the Body tab](AvatarVisualQuality/app-synthetic-b.jpg), and the existing sewn CC0 tee [front](AvatarVisualQuality/app-garment-front.jpg) / [back](AvatarVisualQuality/app-garment-back.jpg).

## Open-source evaluation

| Resource | Assessment and licensing decision |
| --- | --- |
| [MPFB2 v2.0.18](https://github.com/MakeHumanCommunity/mpfb2/tree/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e) | The bundled `base.obj` is the matching HM08 base. [Bundled assets and targets are CC0; add-on code is GPLv3](https://github.com/MakeHumanCommunity/mpfb2/blob/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e/LICENSE.md). [Targets](https://github.com/MakeHumanCommunity/mpfb2/blob/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e/docs/fileformats/target.md) are sparse, indexed position deltas on that exact topology; they do not transfer to an arbitrary USDZ or define scan anatomy. Retained the [already-pinned CC0 body](../DevelopmentAssets/HumanShowcase/NOTICE.txt) and its native coordinate conversion. No MPFB2 code or new targets were added. |
| [Open3D v0.19.0](https://github.com/isl-org/Open3D/releases/tag/v0.19.0) | MIT mesh tooling (retain notices and audit shipped dependencies). Its smoothing, subdivision and decimation are useful offline; they can move observations, change indices or add vertices without recovering missing detail. No reason to ship its Python/C++ stack in iOS. |
| [libigl v2.6.4](https://github.com/libigl/libigl/releases/tag/v2.6.4) | Loop subdivision and related sparse mesh operators are available. Direct files are MPL-2.0; [integrations can have separate terms](https://libigl.github.io/license/). Loop would multiply face count and change correspondence. The source body did not need global subdivision. |
| [meshoptimizer v1.0](https://github.com/zeux/meshoptimizer/tree/v1.0) | MIT with notice retention. Small C/C++ APIs for remapping, cache/fetch order, compression, and attribute-aware simplification. A candidate for offline export if profiling justifies it, not an anatomy or scan reconstruction method. |

No new runtime dependency, proprietary asset, or research-only model was introduced.

## Geometry, loading and performance

Profiles are `[height, chest, waist, hips, shoulders]` in cm. A triangle-pair sweep excluded shared vertices and counted proper, noncoplanar intersections; it is not proof for every possible input or a physical fit measurement. Native tests also check metric sections, unit normals, same topology across shapes, noncollapsed faces, and three welded material borders.

| Synthetic profile | Before: crossing pairs | After: crossing pairs |
| --- | ---: | ---: |
| `[175, 96, 80, 98, 44]` | 18 | 0 |
| `[152, 112, 112, 122, 39]` | 18 | 0 |
| `[198, 86, 67, 88, 49]` | 18 | 0 |
| `[120, 170, 170, 180, 28]` | 86 | 0 |
| `[220, 60, 45, 65, 65]` | 17 | 0 |

| Measurement | Before | After |
| --- | ---: | ---: |
| Display vertices / triangles | 14,286 / 28,267 | 13,556 / 27,108 |
| Cold asset load + first shape, optimized x64 host | 96.10 ms | 60.23 ms |
| Warm shape median / p95, 30 shapes on optimized x64 host | 1.70 / 2.38 ms | 4.24 / 5.87 ms |
| Simulator reference RSS, sampled 13 s after launch | 185,844 KiB | 142,172 KiB |
| Simulator synthetic scan B RSS, same sampling | 205,420 KiB | 163,656 KiB |
| 256 × 332 offscreen renderer snapshot median, 15 samples | 3.85 ms | 3.75 ms |

The offscreen timings include readback and do not measure device FPS. A second candidate run had a 31.18 ms median on the same simulator, so the data do not establish a rendering speedup. Warm shaping costs more CPU but is off the main actor. RSS and cold timings are individual observations, not device guarantees.

## Verification and handoff

The [native Files re-verification](ONYOU_PREPARED_GARMENT_MVP.md#native-files-re-verification) passed against this build on a fresh simulator and records the remaining picker automation and device limits.

- **Debug:** Simulator app built with Xcode 26.5 using only command-line Swift solver limits (no project settings change).
- **Native unit/evidence:** 39 of 41 passed in the scoped run; the corrected narrow-viewport test passed separately after rendering a frame before projecting. This yields 40 passing cases, including 17 garment tests and scan persistence, corrupted-asset recovery, scale and texture checks. The existing `testPerOwnerRevealReduceMotionCameraFramingAndAccessibilityRelease` failed at the immediate `SCNView` deallocation assertion on both the original PR #36 app and the candidate. It was not changed.
- **Native UI:** Initial avatar render, orbit and pinch passed. Measurement edit/cancel/save/history and saved-scan try-on/reopen passed. The existing end-to-end Files automation was blocked selecting the package in a clean simulator app container; the picker stayed open. The updated normal app reopened the exact prepared tee and rendered both texture sides; its saved package and the two older imported packages remained byte-identical. The garment loader, placement conventions and package format were not changed.
- **Optimized Release:** The stock `-O` simulator build failed with the pre-existing Swift type-check timeout in `Sources/OnYou/BodyScanFlowView.swift:79:112`. This scanner file is unchanged from `main` and PR #36. No avatar-specific Release diagnostic was reported before that failure, and no scanner workaround is committed.
- **Real scan boundary:** The actual path remains Apple's textured USDZ through `PreparedAvatarScene` and `ScannedAvatarGeometry`, not the measurement illustration. Synthetic A and B had no duplicate positions, degenerate triangles, or nonmanifold edges to clean. A boundary-fixed Taubin pass on copies still moved vertices by up to 5.87 / 6.39 mm; no cleanup, welding, remeshing, or anatomy inference was adopted. The saved B fixture matched its source bytes. Insufficient personal captures still use the existing explicit failure/recovery path, not a successful reference-body substitute.
- **Aashu / physical pass:** Validate real helper-held LiDAR captures in varied clothing, check observed coverage and independently measured scale, confirm retry/relaunch keeps the last accepted scan, and measure frame pacing/memory on the target iPhone. No real subject was scanned in this pass; fixture compatibility does not validate reconstructed anatomy or physical garment fit.
