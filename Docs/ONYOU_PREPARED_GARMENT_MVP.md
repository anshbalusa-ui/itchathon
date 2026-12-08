# Prepared garment: local visual preview and avatar handoff

Branch base: integrated `main` at `7e70cdd6048929a9af6d7303238fba9c58bb70a9` (founder context). This branch selectively reuses the publication decoder, exact surface hash, protected brand-garment store, authored-reference meshes and SceneKit preview from drafts [#34](https://github.com/anshbalusa-ui/itchathon/pull/34) and [#35](https://github.com/anshbalusa-ui/itchathon/pull/35). The software fixture comes from the five-piece CC0 T-shirt block developed in [#33](https://github.com/anshbalusa-ui/itchathon/pull/33). The scanner, avatar store, camera-derived Closet garments, Studio, and Manufacturing branches are not replaced or merged.

The completion follow-up starts at PR [#36](https://github.com/anshbalusa-ui/itchathon/pull/36) head `00350203989f5d66cbe1285e8c3d0fa14453df70`. Aashu's pushed snapshot, `b3e0397eb6ac1ce8ab13b84e00a645e1a49a6e8c`, already underlies `main` and has no additional shared registration API. This follow-up changes verification only; both publication formats, production code and the original golden fixture are unchanged.

## Real garment input and offline conversion

The blue DARE garment is **not converted**. The inspected branches, local project worktrees and founder materials did not contain its editable sewing data. The existing photos and Opticut screenshots are not geometry. Obtain the authorized editable pattern (prefer the original CLO/Browzwear project, or DXF AAMA/ASTM with grading/piece data as applicable), exact style and size, units and one known dimension, seams/notches/folds/ease and finish instructions, matching physical sample, available texture/trim references and known fabric information. Confirm permission for local derived geometry/imagery and for any planned distribution. Keep originals, source photographs and intermediate authoring files private. The consumer package includes the declared provenance and source digest, not source files.

- **First choice for an apparel-native source:** have the authorized operator open it in its native tool. [CLO's OBJ export](https://support.clo3d.com/hc/en-us/articles/115000494107-3D-File-OBJ-Import-Export) supports garment selection, welded/thin geometry, unified UVs and unit/axis settings. There is no verified installed licensed CLO/Browzwear runtime here; obtain tool access and output rights before using it. No account, purchase or agreement was made.
- **Assisted fallback:** Blender 4.5 LTS works commercially under the [GPL and its output terms](https://docs.blender.org/manual/en/4.5/getting_started/about/license.html). It has [sewing springs](https://docs.blender.org/manual/en/4.5/physics/cloth/settings/shape.html) and [OBJ export](https://docs.blender.org/manual/en/4.5/files/import_export/obj.html), not native recognition of retailer seam semantics. With authorized vector pieces and an explicit seam map an operator can build and inspect the sewn mesh there. An automated retailer-pattern stitcher, vendor import and this route's drape have not been validated.

For either tool: verify the source size and a known length after import; assemble the actual finished seam lines (not the allowance outline), match notches and orientation, inspect the complete fixed standing garment from front/back, and export only that garment. Triangulate; preserve authored normals and winding; bake appearance into one normalized UV atlas and an sRGB PNG. Record the actual export scale, positive right/up/front and garment high-shoulder datum from the authoring scene, not from eyeballed mesh bounds. Choose a chromatically correct 8-bit RGB/RGBA, non-interlaced PNG stripped of metadata and animation chunks. Do not discard a known scale or texture to make an invalid asset import. If fabric is unknown, omit `--material-name`; a fabric label is not measured mechanics.

```sh
python3 -B Tools/PreparedGarment/convert.py --help
```

Pass the OBJ with `--obj`, explicit PNG with `--texture` when present, the written `--units`, `--axes` and `--origin`, exact public IDs/revisions and size, `--source-kind authorized-pattern`, the source digest and actual tool/version and rights notice. `--axes` lists the signed **source axes** for canonical x, y, z. For example, `--units mm --axes=+X,+Z,-Y --origin=10,20,30` maps the source datum `(10,20,30)` to `(0,0,0)` and a point 100 mm farther along source +Y to `(0,0,-0.1)` m. The converter copies no OBJ materials or file references, splits vertex attributes at UV/normal seams without moving positions, and refuses nonfinite, degenerate, reflected, oversized, or unsupported input before replacing an earlier output. Inspect the resulting package in Native and check a second known dimension. The OBJ is interchange for the offline operator only; the app does not execute or interpret arbitrary OBJ/USDZ assets.

## Package and fixture identity

[The v2 contract](../Shared/Contracts/published-garment-package-v2.schema.json) is a bounded, self-contained `.onyougarment` UTF-8 JSON document. It extends the reviewed indexed-mesh format with a verified embedded PNG and per-vertex OBJ-style UVs. The native stack can use a pinned USDZ for body capture, but unrestricted garment USDZ would require separate archive, external-reference and decoded-resource admission; it is deliberately not an import path here. Existing v1 publications still decode under the [unchanged v1 schema](../Shared/Contracts/published-garment-package.schema.json); their authored reference and lack of personal placement remain unchanged.

`product.id` identifies the garment, `product.garmentRevisionId` its asset revision, and `size.id` and `size.specificationRevisionId` the exact labelled size. This version admits `tee`, one material appearance and one optional PNG. Geometry SHA-256 covers the exact mesh JSON (including normals and UVs). The existing `onyou-surface-v1` SHA-256 covers canonical little-endian Float32 XYZ and UInt32 indices. Exact image bytes have their own SHA-256. The reader calculates the whole-package digest for external comparison; these hashes are **integrity**, not publisher authentication. Bounds: 8 MiB envelope, 3 MiB mesh, 50,000 vertices, 300,000 indices, one ≤4 MiB/2048 × 2048 PNG. Neither format contains resolvable paths or network dependencies.

[Prepared tee](../Shared/Contracts/Fixtures/prepared-tee-v2.onyougarment) is a **software-only pattern-derived test fixture**, not a third-party sample or physically sewn validation. It retains the exact reviewed v1 `Roomy` positions, normals and indices (2,620 vertices, 12,150 indices) from the 0.74 m Studio design generated by `parametric-preview-v1`. The original reproducible authoring route is [the pinned Studio fixture script](https://github.com/anshbalusa-ui/itchathon/blob/3fd537ed32dcea9b8cc5af6907465465d0a15667/Studio/scripts/published_fixture.ts). The v2 builder consumes that reviewed golden file, verifies the CC0 template, adds normalized planar UVs over the authored X/Y bounds, and embeds the included asymmetric software-test texture. This is a proportion surface with all five pattern pieces represented, not a welded cloth result. The included pattern template and test image can be used for reproducing the software fixture; no retailer data is present.

| Fixture identity | Value |
| --- | --- |
| Publication | `40000000-0000-4000-8000-000000000011` |
| Product / revision | `30000000-0000-4000-8000-000000000007` / `30000000-0000-4000-8000-000000000004` |
| Roomy size / spec | `30000000-0000-4000-8000-000000000005` / `30000000-0000-4000-8000-000000000013` |
| Exact package SHA-256 | `c7a013649a6d54232cd69eb3cdbc053e1e5a7b4d6c903101ce442061491e1a10` |
| Exact mesh SHA-256 | `780ccd303819ba4c8cda8af4cc85142c37b5c6f7278d7793720d3f1e5fc33ba3` |
| Surface SHA-256 | `29f279e2ea7c259090a1d06451c89c0274385e8d25c9d6e0f559a91a7ce5843b` |
| Texture SHA-256 | `e601f890a90b264eda0058714ae138db5b401782f7d8c13ecfc7145709eafe9a` |

```sh
python3 -B Tools/PreparedGarment/build_fixture.py --output /tmp/prepared-tee-v2.onyougarment
cmp /tmp/prepared-tee-v2.onyougarment Shared/Contracts/Fixtures/prepared-tee-v2.onyougarment
python3 -B -m unittest Tools/PreparedGarment/test_convert.py
```

In a Debug build, open **Closet → Published garments → Load pattern-derived test fixture**. In either build, place a permitted `.onyougarment` in Files and choose **Import published garment**. The same admission/store path reads both. The fixtures and Debug import shortcuts are not distributed in the Release app. Open the garment and check **Source and integrity**, **Front**, **Back**, **Reset view**, **Hide garment** and **Show garment**; drag to orbit and pinch to zoom. Fit Model A is a nonpersonal reference; intersections are possible. This is not sewn cloth simulation, contact assessment or size advice.

### OBJ round-trip verification package

[The verification script](../Tools/PreparedGarment/verify_export.py) writes the licensed fixture as a complete triangulated, Z-up OBJ in millimeters, with +X right, −Y front and shoulder datum `(125, −80, 1500)` in source space. It runs the production `convert.py` command with the included PNG atlas, then compares each ordered triangle corner against the licensed source for position, winding, normal and UV. Reindexed vertices are allowed. It checks that the original shape measures `0.792 × 0.7625 × 0.313742188 m` (X/Y/Z), and that the pose, origin, size and exact PNG survive. This is a software fixture, not a DARE asset or a physical fit check.

```sh
work=$(mktemp -d)
python3 -B Tools/PreparedGarment/verify_export.py "$work" | tee "$work/receipt.json"
cp "$work/OnYou-MVP.onyougarment" "$work/schema-input.json"
bun x --bun --package ajv-cli@5.0.0 ajv validate --strict=true --spec=draft7 \
  -s Shared/Contracts/published-garment-package-v2.schema.json -d "$work/schema-input.json"
```

| OBJ round-trip asset | Value |
| --- | --- |
| Publication / revision | `40000000-0000-4000-8000-000000000031` / `40000000-0000-4000-8000-000000000033` |
| Size ID | Roomy · `30000000-0000-4000-8000-000000000005` |
| Mesh | 2,620 vertices · 4,050 triangles |
| Package SHA-256 | `8057b1f0b75e0f5e29ddf74cf213e9b5a79435f2d112a3f692d9a2ec5a31fc7e` |
| Geometry SHA-256 | `3503d13c88510a35c99632cf0370c7721ab64ce4b8e50af3fc08ac919dc6c7b1` |
| Surface SHA-256 | `96e19c387233bc51dfed251f9ea694b6db7dbdd7e0a402976f9563b72eb09211` |
| PNG SHA-256 | `e601f890a90b264eda0058714ae138db5b401782f7d8c13ecfc7145709eafe9a` |

## Aashu: attach to the existing accepted avatar scene

| Required | Contract |
| --- | --- |
| Garment space | `onyou-y-up-m`: meters, right-handed, +Y up, +Z front, counter-clockwise triangles. One high-shoulder datum at garment `(0,0,0)` and pose `authored-standing-v1`. No extra anatomical points are inferred. The standalone reference uses `(0,1.5,0.055)` m; **never reuse that number for a person**. |
| Avatar identity | Use the actual `scans.asset` (`AvatarScanAsset`) from the accepted local avatar store. Bind registration to `asset.record.id` and the exact `asset.record.sha256` of the USDZ, and render that same asset, not any reference model. |
| Registered scene | Aashu supplies `PublishedPreviewTarget.PersonalRegistration(schemaVersion: 1, ...)` for that exact displayed avatar. Set `metersPerSceneUnit: 1` only after independently validating metric scale, with the calibration/reference receipt in `independentScaleEvidence`. Use compatible `.registeredStanding` and `.upperTorso`. Existing depth estimate/declared height alone does not qualify. |
| Body datum | Supply `frame` with stable frame ID, provenance, anatomical right/up/front unit vectors and the verified high-shoulder point, all in the destination scene frame. Supply `bounds` in that same frame. Basis must be finite, orthonormal and right-handed; the anchor must be in bounds. |
| Rigid mapping | The column-major transform is `[right, up, front, highShoulder]` in homogeneous coordinates. Place the returned node under the registered metric scene root, **not** a scaled raw-avatar node. Only the garment node transform changes; do not scale, warp, re-export or substitute the mesh. |

1. Use the admitted `PublishedGarment` from `BrandGarmentStore` or decode the permitted package bytes with `PublishedGarmentPackage.decode(_:sourceName:)`. Check publication, revision, size and `prepared.packageSHA256` against the delivery receipt before attaching it.
2. Call `garment.placement(for: acceptedAsset, registration: registration)`. Only `.personal(let transform)` is success for the real scene. `PublishedGarmentScene.makeGarmentNode(for: garment, placement: transform)` returns the same indexed textured mesh; add it to the registered scene. `placement(for: PublishedPreviewTarget)` also supports the authored/nonpersonal fixture checks independently.
3. Show the `.unavailable` issue if the file no longer verifies, evidence is missing/stale, pose is unsupported, or the frame/anchor is invalid. Do not substitute the reference model, the old photo-derived shell or a prior scan. The current saved scan record does not provide independent scale, standing registration, or the high-shoulder datum by itself; this branch does not change that pipeline.
4. Agree on the high-shoulder landmark convention and reference stance with the pattern operator; check independently measured scale and that the garment and avatar reference points correspond on the supported iPhone. Then combine the actual authorized one-size garment with that same person's accepted USDZ. The fixture or simulator alone cannot pass this joint acceptance test.

```swift
let garment = try PublishedGarmentPackage.decode(packageBytes, sourceName: fileName)
// Compare publication, revision, size and prepared.packageSHA256 with the receipt before placing.
switch garment.placement(for: acceptedAsset, registration: registration) {
case .personal(let transform):
    registeredSceneRoot.addChildNode(PublishedGarmentScene.makeGarmentNode(for: garment, placement: transform))
case .unavailable(let issues):
    presentPlacementError(issues.map(\.explanation))
default:
    presentPlacementError(["The accepted avatar did not qualify for personal placement."])
}
```

## Software verification

- `python3 -B -m unittest Tools/PreparedGarment/test_convert.py`: six passed. Two full `verify_export.py` runs generated byte-identical OBJ and package files. Ajv accepted the actual output and rejected the null-texture/UV mismatch. The existing `build_fixture.py` result still matched its golden bytes.
- `xcodebuild … build-for-testing` (Xcode 26.5, Debug, x86-64 simulator) passed. `test-without-building` ran 34 existing tests: 7 prepared-package, 8 legacy publication, 18 Closet and 1 privacy manifest, all passed before adding the staged integration case. The synthetic registration test verified exact USDZ binding, rejected stale evidence and preserved point distances. Debug inherited the documented CLI-only Swift solver allowances (`-solver-expression-time-threshold=90`, `-solver-scope-threshold=8000000`, `-solver-memory-threshold=536870912`, each via `-Xfrontend`) and exclusion of unrelated `BodyScanUXTests.swift` from this build. No checked-in build settings or production files were excluded.
- **Current converted-asset native rendering is not verified.** The new `FitCheckTests/PreparedGarmentTests/testConvertedOBJWithNativeStoreAndRenderer` compiled. For this check, copy the exact `OnYou-MVP.onyougarment` after `build-for-testing` into `Debug-iphonesimulator/On You.app/PlugIns/FitCheckTests.xctest/`, then run the selector with `xcodebuild test-without-building -xctestrun …`. The staged bytes matched, but app installation stalled and the independent retry timed out before the test case started. This check uses the real production store and SceneKit, not the Files picker.
- **Current UI and Files are not verified.** The standalone Files test stalled looking for Browse before any file selection. After a simulator restart, XCTest failed initialization with `Timed out while loading Accessibility`; the bundled preview runner also aborted during bootstrap. No garment-specific lifecycle defect was demonstrated. PR #36's earlier case-level Files pass and controls pass remain historical only. Re-run `FitCheckUITests/PreparedGarmentUITests` on a healthy simulator. Stage the exact `OnYou-MVP.onyougarment` and two same-publication invalid copies in Files: `OnYou-invalid.onyougarment` with `schemaVersion` set to `99` and `OnYou-bad-texture.onyougarment` with `visualMaterial.texture.data` set to `""`. Give the UI test runner `ONYOU_PREPARED_FILES_ID` and `ONYOU_PREPARED_FILES_SHA256` from the receipt.
- **Optimized Release is not verified.** `xcodebuild -project 'On You.xcodeproj' -scheme FitCheck -configuration Release -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath \"$work/Release\" -jobs 5 CODE_SIGNING_ALLOWED=NO build` timed out during compilation. The `ARCHS=x86_64` retry for the actual iPhone 17 simulator also timed out, before a new Swift diagnostic. The unchanged PR #36 source previously failed in `Sources/OnYou/BodyScanFlowView.swift:79:112`: “the compiler is unable to type-check this expression in reasonable time.” `Tests/BodyScanUXTests.swift:147:22` hit the equivalent error in the earlier default test target. Neither was modified. The standalone resource stage script passed its Debug/Release exclusion check; that is not a Release app build.
- The historical `Tests/TryOnSceneTests.swift:123` teardown failure concerns a weak `SCNView` in `BodySceneView.Coordinator`'s accessibility actions, not the published-garment renderer. Those source/test paths are unchanged from `main`, and that case was not rerun.
