# Prepared garment: local visual preview and avatar handoff

Branch base: integrated `main` at `7e70cdd6048929a9af6d7303238fba9c58bb70a9` (founder context). This branch selectively reuses the publication decoder, exact surface hash, protected brand-garment store, authored-reference meshes and SceneKit preview from drafts [#34](https://github.com/anshbalusa-ui/itchathon/pull/34) and [#35](https://github.com/anshbalusa-ui/itchathon/pull/35). The software fixture comes from the five-piece CC0 T-shirt block developed in [#33](https://github.com/anshbalusa-ui/itchathon/pull/33). The scanner, avatar store, camera-derived Closet garments, Studio, and Manufacturing branches are not replaced or merged.

The independent assembly follow-up continues draft [PR #36](https://github.com/anshbalusa-ui/itchathon/pull/36) from `4f01d7c5b263d397ed22cad2a9109b9ac449c39c`. The refreshed `main` still ends at `7e70cdd`, and [PR #35](https://github.com/anshbalusa-ui/itchathon/pull/35) remains separate at `3fd537e`. Its MuJoCo experiment supports a coupon and one side seam, not a complete tee. This follow-up leaves the app, converter, contracts, original golden fixture and Aashu's scanner/registration paths unchanged.

## Real garment input and offline conversion

The blue DARE garment is **not converted**. The inspected branches, local project worktrees and founder materials did not contain its editable sewing data. The existing photos and Opticut screenshots are not geometry. Obtain the authorized editable pattern (prefer the original CLO/Browzwear project, or DXF AAMA/ASTM with grading/piece data as applicable), exact style and size, units and one known dimension, seams/notches/folds/ease and finish instructions, matching physical sample, available texture/trim references and known fabric information. Confirm permission for local derived geometry/imagery and for any planned distribution. Keep originals, source photographs and intermediate authoring files private. The consumer package includes the declared provenance and source digest, not source files.

- **First choice for an apparel-native source:** have the authorized operator open it in its native tool. [CLO's OBJ export](https://support.clo3d.com/hc/en-us/articles/115000494107-3D-File-OBJ-Import-Export) supports garment selection, welded/thin geometry, unified UVs and unit/axis settings. There is no verified installed licensed CLO/Browzwear runtime here; obtain tool access and output rights before using it. No account, purchase or agreement was made.
- **Assisted fallback:** Blender 4.5 LTS can be used commercially under the [GPL and its output terms](https://docs.blender.org/manual/en/4.5/getting_started/about/license.html). It supports [OBJ export](https://docs.blender.org/manual/en/4.5/files/import_export/obj.html) and [sewing springs](https://docs.blender.org/manual/en/4.5/physics/cloth/settings/shape.html), but does not recognize retailer seam semantics. The executed static workflow below welds the authorized finished stitch lines in Blender; it does not run cloth physics.

For either tool: verify the source size and a known length after import; assemble the actual finished seam lines (not the allowance outline), match notches and orientation, inspect the complete fixed standing garment from front/back, and export only that garment. Triangulate; preserve authored normals and winding; bake appearance into one normalized UV atlas and an sRGB PNG. Record the actual export scale, positive right/up/front and garment high-shoulder datum from the authoring scene, not from eyeballed mesh bounds. Choose a chromatically correct 8-bit RGB/RGBA, non-interlaced PNG stripped of metadata and animation chunks. Do not discard a known scale or texture to make an invalid asset import. If fabric is unknown, omit `--material-name`; a fabric label is not measured mechanics.

```sh
python3 -B Tools/PreparedGarment/convert.py --help
```

Pass the OBJ with `--obj`, explicit PNG with `--texture` when present, the written `--units`, `--axes` and `--origin`, exact public IDs/revisions and size, `--source-kind authorized-pattern`, the source digest and actual tool/version and rights notice. `--axes` lists the signed **source axes** for canonical x, y, z. For example, `--units mm --axes=+X,+Z,-Y --origin=10,20,30` maps the source datum `(10,20,30)` to `(0,0,0)` and a point 100 mm farther along source +Y to `(0,0,-0.1)` m. The converter copies no OBJ materials or file references, splits vertex attributes at UV/normal seams without moving positions, and refuses nonfinite, degenerate, reflected, oversized, or unsupported input before replacing an earlier output. Inspect the resulting package in Native and check a second known dimension. The OBJ is interchange for the offline operator only; the app does not execute or interpret arbitrary OBJ/USDZ assets.

## Independent CC0 tee: actual pattern assembly

The [pinned PR #33 pattern definition](https://github.com/anshbalusa-ui/itchathon/blob/992b61639dd4152b73062bdcd03757468362aaf7/Shared/Contracts/examples/pattern-definition.example.json) is Studio generator `1.0.0`, topology `tshirt-5-piece-v1`, size **Base**. Its exact 2D SHA-256 is `e209c38bc25542f74ae5befcc00bcc33b90ea88aad0cdb798a7f4b4e3a5239e7`. The authored block is [CC0-1.0](https://creativecommons.org/publicdomain/zero/1.0/), which permits commercial use and derivatives. This fixture's derived mesh and original test atlas are CC0-1.0. No retailer pattern, personal data, accounts or paid tools were used. This is **not Ben's garment**.

The finished 2D measurements are 700 mm high shoulder to hem, 560 mm chest width, 540 mm hem width, 440 mm shoulder span, 220 mm sleeve length, 190 mm half sleeve opening, and 180 × 80 mm front neckline. [The Blender script](../Tools/PreparedGarment/assemble_tee.py) meshes the actual front, back, left sleeve, right sleeve and neckband. It reads the finished lines/cubics in meters, excludes the 10 mm cutting allowance, and pairs shoulders, sides, caps and underarms by the source seam directions. Cap and armhole samples meet at the paired mid-arc notches; correspondence distributes the authored 3% cap ease. The band has 90% of the matching neckline rest length and a 45 mm strip folded to one visible 22.5 mm ply, including its end join. The reflected upper attachment shares the lower ply seam instead of adding coincident faces. Hems are finished edges, not modeled turn-ups or stitch thickness.

Blender 4.5.6 LTS (`a78963ed6435`, Intel macOS) produced one connected, consistently wound shell: **2,303 welded vertices, 4,470 triangles, four open boundary loops** (neck, two cuffs, body hem) and no non-adjacent self-overlaps in the Blender BVH check. Front, back and oblique inspection showed continuous shoulders, sides, sleeves and collar. The resulting projected X/Y/Z extents are **703.790 × 713.500 × 263.244 mm**, not a new size specification. The centered high-shoulder datum is the midpoint of the two front neck-to-shoulder joins: `(0, 0, 700)` in the millimeter OBJ. OBJ +X is right, +Z up, and −Y front.

The [front](../Tools/PreparedGarment/fixtures/sewn-tee/front.jpg) and [back](../Tools/PreparedGarment/fixtures/sewn-tee/back.jpg) are offline Blender renders of the **exact packaged mesh and atlas**, showing the orange front badge and green back mark. A separate Blender overlay used the nonpersonal CC0 Fit Model A body at the same `(0, 1.5, 0.055)` m rigid placement as On You. It flagged 312 garment triangles crossing the reference, visibly at the rear shoulders and hips. The garment was not resized to hide this. These are not SceneKit screenshots or evidence of contact, fabric behavior, or fit.

### Reproduce and import

From the repository root, with Blender 4.5.6 LTS and its bundled Python 3.11.11 available:

```sh
work=$(mktemp -d)
BLENDER=/Applications/Blender.app/Contents/MacOS/Blender
PYTHON=/Applications/Blender.app/Contents/Resources/4.5/python/bin/python3.11
curl -fsSL https://raw.githubusercontent.com/anshbalusa-ui/itchathon/992b61639dd4152b73062bdcd03757468362aaf7/Shared/Contracts/examples/pattern-definition.example.json \
  -o "$work/pattern.json"
"$BLENDER" --background --factory-startup --threads 2 --python-exit-code 1 \
  --python Tools/PreparedGarment/assemble_tee.py -- "$work/pattern.json" "$work"
"$PYTHON" -B Tools/PreparedGarment/verify_sewn_export.py "$work/pattern.json" "$work"
cmp "$work/OnYou-Sewn-Tee.onyougarment" Tools/PreparedGarment/fixtures/sewn-tee/OnYou-Sewn-Tee.onyougarment
cp "$work/OnYou-Sewn-Tee.onyougarment" "$work/sewn-v2.json"
bun x --bun --package ajv-cli@5.0.0 ajv validate --strict=true --spec=draft7 \
  -s Shared/Contracts/published-garment-package-v2.schema.json -d "$work/sewn-v2.json"
```

The verifier calls the unchanged `convert.py` with `--units mm --axes=+X,+Z,-Y --origin=0,0,700`, exact publication/size IDs, and a 384 × 256 RGB atlas mapped onto the five pattern-panel UV islands. It compares ordered triangle-corner positions, normal directions and UVs, measured Blender extents, embedded PNG bytes and hashes. The [shipped receipt](../Tools/PreparedGarment/fixtures/sewn-tee/preview-receipt.json) includes exact OBJ, package, geometry, surface and PNG SHA-256 values. The [366,556-byte package](../Tools/PreparedGarment/fixtures/sewn-tee/OnYou-Sewn-Tee.onyougarment) has 2,477 vertices after UV seam splitting, the same 4,470 triangles, publication `40000000-0000-4000-8000-000000000041`, garment revision `40000000-0000-4000-8000-000000000043`, and Base size `87b2596d-e5e3-48e7-9e34-4e6e7d186d22` / spec `8dee9d49-d854-4756-bfbc-563c6309f511`. Repeated runs on the recorded toolchain produced byte-identical OBJ, atlas, package and receipt. Use the shipped bytes when verifying its identity on a different toolchain.

In Debug or Release, put the package in Files and choose **Closet → Published garments → Import published garment**. Open **Digitally sewn CC0 tee**, compare **Source and integrity** against the receipt, then check front/back, drag, pinch, visibility and reopen. The new file is not bundled or substituted for the existing Debug fixture.

This authoring recipe is intentionally specific to the pinned pattern. For a new authorized piece set, first verify known dimensions, separate stitch and cut outlines, and confirm ordered seam directions, matching notches, allowances, folds and intentional length differences. Use a licensed apparel tool or author a new Blender layout with those seams before exporting to the same converter. No generic DXF import, automatic panel placement, darts, pleats, lining, fasteners, calibrated stretch or fit is supported by the fixture script.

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

- **Executed offline:** six converter unit tests passed. The original `build_fixture.py` golden matched byte-for-byte. The prior illustrative `verify_export.py` package also matched with Python 3.14.7; Blender's Python 3.11.11 preserved its Float32 surface and PNG but serialized different mesh bytes. The new sewn export passed source-to-package verification, repeat-byte comparison and strict Draft 7 validation; Ajv rejected the UV mesh with a null texture.
- **Executed resource check:** the unchanged `Project.json` staging script preserved golden fixture bytes in Debug and removed the Debug-only assets in Release while retaining the exact authored model and its license/notice. The independent package was absent from both staged apps.
- **Native runtime blocked:** CoreSimulator booted an isolated iPhone 17 on iOS 26.5 and listed it as available. Xcode 26.5 still listed only a generic simulator destination. The prior compiled `testConvertedOBJWithNativeStoreAndRenderer` and bundled prepared-garment UI selector were attempted by ID and name respectively; both commands stopped at destination resolution, before any test began. A fresh Debug `build-for-testing` in this checkout timed out. Both changed garment test files passed scoped Swift typechecking against the retained Debug app module; no native import, SceneKit rendering, UI controls, persistence or failed-import recovery of the sewn asset ran. The earlier native test passes at the baseline are not evidence for the new asset.
- **Optimized Release not verified:** the prior normal and x86-64 Release builds timed out; there was no new optimized retry after the fresh Debug timeout and simulator discovery failure. The inherited type-checking diagnostics in `Sources/OnYou/BodyScanFlowView.swift` and `Tests/BodyScanUXTests.swift` remain outside garment ownership. Neither file nor the published-garment production paths were edited.

### Native checks on a healthy simulator

Build the `FitCheck` scheme for testing with XcodeGen and Debug. If required by the inherited compiler limits, use CLI-only `EXCLUDED_SOURCE_FILE_NAMES=BodyScanUXTests.swift` and `OTHER_SWIFT_FLAGS='$(inherited) -Xfrontend -solver-expression-time-threshold=90 -Xfrontend -solver-scope-threshold=8000000 -Xfrontend -solver-memory-threshold=536870912'`. Do not change checked-in settings or exclude production code.

1. Copy the shipped `OnYou-Sewn-Tee.onyougarment` and `preview-receipt.json` into `Debug-iphonesimulator/On You.app/PlugIns/FitCheckTests.xctest/` in the test products. Copy the distinct `OnYou-MVP.onyougarment` from `verify_export.py` into the same bundle. Run `xcodebuild test-without-building -xctestrun <run-file> -destination 'platform=iOS Simulator,id=<simulator-id>' -parallel-testing-enabled NO` with `-only-testing:FitCheckTests/PreparedGarmentTests` and `-only-testing:FitCheckTests/PublishedGarmentTests`. The sewn and prior OBJ cases each check production import, failed replacement, exact reopen and SceneKit front/back/visibility.
2. On an isolated simulator with no existing publication of that ID, stage the sewn package and two same-publication invalid copies in Files: `OnYou-Sewn-invalid.onyougarment` with `schemaVersion` set to `99`, and `OnYou-Sewn-bad-texture.onyougarment` with `visualMaterial.texture.data` set to `""`. Set `ONYOU_SEWN_FILES_SHA256` in the UI test runner environment to the shipped `packageSha256`. Run `FitCheckUITests/PreparedGarmentUITests/testFilesImportsSewnTeeAndKeepsExactAsset` and `testBundledPreparedGarmentControlsAndIdentity` with the same runner. The earlier `testFilesImportsPreparedGarmentAndRefusesUnknownVersion` instead uses the prior round-trip package, `OnYou-invalid.onyougarment`, `OnYou-bad-texture.onyougarment` and the prior receipt's `ONYOU_PREPARED_FILES_ID` and `ONYOU_PREPARED_FILES_SHA256`.

### Native Files re-verification

Verified the Debug app at `0193f35` on a fresh iPhone 17 simulator (iOS 26.5, x86-64; Xcode 26.5 build 17F42) with the standard app bundle ID. The shipped [digitally sewn CC0 tee](../Tools/PreparedGarment/fixtures/sewn-tee/OnYou-Sewn-Tee.onyougarment) went through **Closet → Published garments → Import published garment → Files**. No Debug garment shortcut or preloaded store was used. After relaunch, the saved package matched the shipped file byte-for-byte and its SHA-256 matched the [export receipt](../Tools/PreparedGarment/fixtures/sewn-tee/preview-receipt.json). Native captures show the orange front badge and green back mark. Front/back controls, drag rotation, pinch zoom, reset, and hide/show worked on Fit Model A. The known shoulder and hip intersections are visible in the reference preview; this is not a physical fit check.

| Input selected through Files | Observed result |
| --- | --- |
| Exact second copy under a different filename | No error or duplicate row; original filename retained |
| Valid package with the same publication ID but a different product name | Rejected as conflicting bytes |
| Package truncated to 65,536 bytes | Rejected as malformed |
| Empty texture payload | Rejected as missing, damaged, or unsupported texture |
| Geometry, canonical surface, or PNG digest set to 64 zeros, one per copy | Each rejected by the integrity check |
| Package version `99` | Rejected as unsupported |

After each rejection, the sewn tee and a separately imported v1 garment remained listed. After relaunch, the store contained exactly those two rows and both files still matched their original inputs byte-for-byte.

| Native check | Result |
| --- | --- |
| Checked-in `PreparedGarmentUITests/testFilesImportsSewnTeeAndKeepsExactAsset` with the three documented Files inputs | 1 passed |
| Expanded Files matrix with a temporary XCTest driver | 1 failed with the target present but offscreen; 1 passed with a cell tap that scrolled it into view |
| Independent `PreparedGarmentTests` and `PublishedGarmentTests` | 17 passed, including the sewn and OBJ receipt fixtures, admission, persistence, and native SceneKit preview |
| `OnYouTests`, `AvatarScanTests`, and the narrow-viewport `TryOnSceneTests` case | 14 passed |
| `OnYouUITests/testReferenceAvatarRendersAndSupportsOrbitAndZoom` | 1 passed |

No tests were skipped in those runs. The earlier re-signed test app stalled in Files after a cell tap; the standard bundle on the fresh simulator did not reproduce that stall. The exact trigger in the earlier simulator is unconfirmed. The expanded run confirmed an offscreen automation failure, not a production import failure. No picker automation, production garment code, package validation, or scanner code changed.

**Build and device limits.** The unrestricted Debug test build hit a Swift type-check timeout at `Tests/BodyScanUXTests.swift:147`. The scoped runs used the documented command-line solver limits and test-file exclusion; no production source was excluded. Optimized Release was not rerun; the previously recorded `BodyScanFlowView.swift:79` compiler blocker remains open. On a supported physical iPhone, manually verify local and iCloud Files import, both textures and gestures, and persistence after relaunch. Actual LiDAR capture, independent scale and standing registration for personal placement, and physical fit remain unverified. The improved Body tab and saved scan pipeline were exercised independently; the published garment still uses its authored reference and does not become a registered personal preview.
