# On You Studio

Local-first, desktop-browser T-shirt development workspace. Separate from the native **FitCheck** iOS module: no Node dependency is added to the shopper application.

## Install and launch

Use Node.js **22.12+ in the 22.x line** (implementation environment: 22.21.1) and npm. From the repository root:

```sh
cd Studio
npm ci
npm run dev
```

Open the printed localhost URL (normally `http://127.0.0.1:5173`). Use a current desktop Chrome, Edge, Firefox or Safari with IndexedDB and Web Crypto. 3D requires WebGL2; 2D, saving and project packages remain available when 3D is unsupported. Run on localhost or HTTPS, not by opening `index.html` as a file.

Production:

```sh
npm run typecheck
npm run build
npm run preview -- --port 4173
```

`dist/` is the deployable static application. No backend, account, credentials, analytics or body uploads. Dependencies are exact-version pinned with `package-lock.json`. Install only inside `Studio/`.

## Designer workflow

1. On **Projects**, name the project and garment, select **Parametric short-sleeve T-shirt · v2**, then **Create project**. Creation saves locally; failed storage leaves a retryable unsaved draft. The v1 illustration remains available for compatibility.
2. In **Measurements**, select a size and **cm** or **in**. Edit body length, flat chest/hem width, shoulder width, sleeve length/opening, or neck width/depth. Focus a measurement to inspect its actual construction-piece diagram. Body length and chest width also have keyboard-accessible drag handles. Invalid values keep the last valid geometry visible and block saving until corrected or discarded.
3. Choose front/back technical flats, all five construction pieces, or an individual piece. Toggle seam allowances, grainlines and notches; zoom/pan or **Fit drawing**. Solid lines are finished seam boundaries; outer dashed lines are cutting boundaries. This sheet is not a fabric marker.
4. **Size chart & grading** adds your own size labels, edits each size, selects the base size, and sets independent per-measurement deltas from that base. Zero length grading stays zero when chest grading changes. Unsupported construction identifies the affected size instead of silently skipping it.
5. The existing 3D controls orbit/zoom and select **Front**, **Side**, **Back**, or **Reset**. **Fit Model A/B** replace the actual reference body, not the garment size. Dimension-driven garment buffers are regenerated separately from the body. This is an illustrative proportion preview, not draping or collision validation.
6. **Save project** (Command/Ctrl-S) acknowledges IndexedDB commit before reporting success. Design, specification and grade changes append immutable garment revisions. Project name, fitting model, unit, selected size and view settings do not create garment revisions.
7. **Compare & history** compares sizes or saved revisions through measurement/size-chart differences, meter-based pattern overlays and a wireframe garment in the same 3D camera. Restore appends a new revision; historical records are unchanged. Legacy designs have no historical POMs: use their explicit upgrade action to start authored defaults while preserving the original revision.
8. **Design** and **Manufacturing** are two workspaces for the same project. In-project navigation retains drafts. **Projects**, **Switch project** and **New project** guard unsaved work. Reopen the last acknowledged save on the same browser origin to recover specifications, sizes, revisions and preview selections.
9. **Specification exports** saves the valid draft first, then downloads CSV for all sizes, structured JSON, or the selected size's SVG pattern sheet with explicit millimeter dimensions and a 1:1 viewBox. SVG screen zoom does not affect exported coordinates. These are preliminary specifications, not factory-approved cutting files.
10. **Export package** downloads a self-contained `.onyou.json` backup including the complete supported editable history and permitted assets. **Import project** validates and creates a separate project; it never overwrites an unrelated project. V1 packages remain supported without inventing historical measurements.

## Transfer an illustrative preview to On You

1. Save a parametric garment revision and select its size and **Fit Model A/B**.
2. Open **Consumer preview**, enter the public brand/product names and rights declaration, and approve the exact displayed revision and size. Keep the generated Brand ID if you want a stable local identity. This is a publisher declaration, not independent rights verification.
3. **Export consumer preview** downloads one `.onyougarment` file. It contains the actual selected mesh, visual color, public identity, source/integrity metadata, and the exact nonpersonal reference pose. It excludes private patterns, specifications, tolerances, grading, other sizes and history.
4. Save or copy the `.onyougarment` into a Files location. In native **Closet → Published garments → Import published garment**, use the system Files picker to select it. Open the imported garment. **Source and integrity** shows the revision, publication and digests; invalid imports cannot replace another item.
5. Inspect **Preview compatibility**. The package's authored A/B target is explicit. The personal state explains missing scale/frame/placement evidence without requiring shopper measurements.

This is local illustrative file transfer, not marketplace publication or verified fit. The two authored references can intersect the shell. No personal body, material simulation, pattern or marker information is sent. Physical-iPhone/AirDrop interoperability is not an established result of the local simulator workflow.

## Distribute to native Discover

1. Open an existing parametric project and save any design edits. In **Discover listings**, select a saved garment revision and one published size. Edit the public brand and product information; the product link is optional and must be HTTPS.
2. Inspect the actual garment in **Consumer listing preview**. This is the same geometry, size, metric placement, and authored Fit Model A that native Discover uses. This does not promise fit, inventory, or identical lighting across the web and native renderers.
3. Approve the exact snapshot and choose **Approve listing & export**. Send only the downloaded `.onyoudiscovery` file, not the editable project or specification exports.
4. In native **Discover → Import listing**, select the file in Files. Swipe vertically or use **Previous/Next**; use the 3D controls, bookmark, and **Details** to inspect it.
5. Reopen the project's listing to make an update. **Export saved listing** re-downloads the last approved bytes without including draft changes. **Approve update & export** publishes a new revision of the same listing. **Withdraw listing** exports a later revision with no garment payload. Import an update or withdrawal on each consumer device; no automatic distribution is implied.

Refer to the [Discovery handoff and verification record](../Docs/ONYOU_DISCOVERY_DISTRIBUTION.md) for sample files and simulator evidence. Plain `.onyougarment` packages still use Closet; they do not imply approval for Discover.

## Manufacturing in Studio

1. Open an existing project. Choose **Manufacturing** and the exact **Saved revision**. Unsaved design edits are never inputs.
2. Enter quantities for each size; `0` explicitly omits one. Review requested garments and required main/rib piece counts. Enter usable main and rib widths (exclude selvages) and piece spacing. Choose centimeters or inches; conversion keeps the same physical dimensions. Maximum 120 pieces per material.
3. Choose main or rib, then **Generate marker**. The full polygon layout shows its fabric edge, cut pieces, grain and any internal assembly fold (not cut-on-fold). Use **Zoom in/out**, pointer drag or canvas arrow keys and **Fit layout**. Activate a piece with click/Enter to inspect exact size, orientation, mirrored identity and pattern revision.
4. Review placed/unplaced counts, fabric width, used length, polygon area, available area and geometric utilization versus a single-lane baseline. Compare like-for-like orders only. A partial marker lists pieces that could not fit; don't use it for cutting.
5. Download complete revision-bound JSON and **1:1 mm SVG**. For an incomplete order only a clearly marked diagnostic JSON is available. For the other material, switch group and generate again. Choose **Design** to return without losing the in-tab order.

Marker order settings aren't a saved design revision. Download the reports before leaving. The marker respects directed grain, source handedness and conservative geometric spacing; it does not include nap variation, pattern matching, shrinkage, defects, ply setup, production margins or factory cut semantics. Its geometric utilization does not estimate fabric to purchase or factory savings.

Terminal alternative from `Studio/`:

```sh
npm run marker -- --authored-example /tmp/onyou-marker-example
npm run marker -- ./project.onyou.json ./order.json /tmp/onyou-my-marker
```

The second command takes the full authoring backup and a v1 order, for example `{"schemaVersion":1,"garmentRevisionId":"<saved revision ID>","materialGroup":"main","usableWidthM":1.3,"spacingM":0.012,"order":[{"sizeId":"<size ID>","quantity":2}]}`. Read revision/size IDs from the specification JSON; run separately for `rib`. Use a new output directory. The CLI returns 2 for a diagnostic-only incomplete placement and 1 for invalid input.

## Optional offline simulation inspection

With the required saved size and authored reference selected, open **Offline experiments**, choose **60 mm** for the stitched experiment and **Export simulation input**. This file contains private specifications and patterns. Follow the [runner guide](../Tools/GarmentSimulationFeasibility/README.md) for pinned Python installation and exact commands.

- **IPC rigid contact:** import the exact input, `result.run.json` and `result.json`. It computes a rigid front-panel sweep against the reference body.
- **MuJoCo cloth:** import the exact input and one cloth JSON. The coupon demonstrates synthetic stretch and bending, and the two-panel experiment demonstrates a sewn right side with stretch only. Both contact a bench plane, not the body. Neither produces a complete sewn garment, calibrated material response or fit prediction.

Split and 3D modes reuse the same camera controls. Select the illustrative or experimental display without changing the authored design. Changed source/draft, failed or unsupported runs cannot provide a result for the current design. Keep the inputs and artifacts if you need to revisit them; inspection is session-local.

## Authored demonstration and early pilot

1. In a new parametric project set body length to **74 cm**. Inspect **All construction pieces** and orbit the 3D preview. Add size **Roomy**, grade chest width by **+4 cm**, and save. Use **Compare & history** with the first saved revision and review deltas, overlays and the shared camera.
2. Open Manufacturing on the new revision; order **1 Base + 2 Roomy**, **130 cm** main width, **1.2 cm** spacing. Inspect actual complete geometry and baseline, download JSON and SVG, then repeat for rib at **45 cm**.
3. Return to Design, select Roomy and Fit Model A, then approve/export the garment and import it into native On You using Files. Check size/revision and compatibility in the native preview. If you want to inspect sewn-side research, separately use a default Base-size authored project and the 60 mm experiment recipe.
4. For a partner review, agree POM/size definitions and use an approved non-sensitive design. Have the designer edit, grade, compare, back up, lay out and export; record friction and errors. Validate real measurements, fabric and cutting semantics against the partner's physical sample separately. Do not substitute the demo for fit, costing, production or rights approval. Do not require accounts, personal scan data or additional capture.

## Storage and recovery

Projects, immutable garment revisions and referenced mesh bytes are transactionally stored in IndexedDB. A failed write leaves the previous acknowledged record intact. Concurrent changes from another tab are rejected rather than silently overwriting newer work; reopen the project before continuing from that newer save. No in-memory fallback is presented as a durable save.

Storage belongs to the exact browser profile and origin (scheme, host and port). Development port 5173 and preview port 4173 have separate stores. Private browsing, clearing site data, storage eviction or loss of the browser profile may remove it. **Browser-local storage is not a permanent backup or an encrypted vault.** Other people/software with access to the profile may access these records. Use exported packages as backups and treat them as design files.

The app requests persistent/durable storage after a successful save where supported, with a manual request control on the footer. A grant reduces automatic eviction risk; it does not protect against clearing data or hardware loss. No cloud sync is implied.

An import error does not change the open or saved project. A storage error leaves edits unsaved and offers the existing Save action for retry. If the preview assets fail to load, use **Retry loading assets**. Unsupported 3D does not block 2D editing or portability.

## Supported representation and limits

- A bounded, provisional short-sleeve T-shirt construction: full front/back body panels, two handed sleeves and a folded neckband; stable point/edge/piece/seam identities, grain, notches, material groups and cut quantities.
- Eight independent garment POMs in canonical meters; cm/in display and optional tolerances; up to eight named sizes with explicit star-from-base grade rules, not mannequin scaling.
- Deterministic line/cubic patterns; closed/simple polygon, seam-length, endpoint and offset validation. Ten-millimeter miter allowances apply to the sampled seam boundary (maximum 0.5 mm curve approximation); these are not production hem/stitch instructions.
- Indexed dimension-driven Three.js garments with actual surface-bound POM endpoints/paths. Reference models retain their licensed original geometry. Right-handed, Y-up, meters, front +Z.
- Consumed V1/V2 project/revision schemas and `GarmentSpecification`, `PatternDefinition`, `SizeSet`, `GradeRule` schemas/examples in `Shared/Contracts/`. V1 immutable records and mesh hashes remain unchanged.
- Packages retain the original six catalog assets once and compact generated patterns/specifications, not one mesh payload per size/edit. Limits remain 12 MiB per package, 3 MiB per mesh, 100 garment revisions, and eight sizes; the byte limit may be reached before those count limits.
- Only maintained template/generator versions and catalog assets are accepted. No arbitrary GLB/SVG/CAD import, imported scripts or network resource loading. Unsupported versions, modified geometry, inconsistent grades and bad hashes are rejected.

**Provisional, not manufacturing approved.** The construction has not received designer/toile approval. Shoulder slope, chest-line placement, cap ease and neckband stretch are authored assumptions, not fabric measurements. The non-isometric 3D mapping preserves the supported POM definitions but does not preserve every seam's spatial length or solve cloth contact. Some valid 2D constructions cannot be positioned in the supported preview pose and produce an explicit preview error without resizing the garment. Model intersections, fit, material response and physical grading remain unverified. No consumer body measurements, personal scans, pressure/tension, fit recommendations, DXF/AAMA/ASTM, tech packs, production nesting or factory-readiness claims.

## Asset rights and reproducibility

Source: the existing `DevelopmentAssets/HumanShowcase/human-showcase-v1.bin` and its `NOTICE.txt` / `LICENSE.txt`. The original MakeHuman **asset** and adapted body are CC0 1.0; the repository's authored shirt/shorts/converter are also CC0. No MakeHuman AGPL software, restricted statistical body model, personal scan or new dataset is imported.

`Studio/public/assets/NOTICE.txt` identifies source hashes, conversions and authored variants. `LICENSE.txt` accompanies the public assets. The source payload remains unchanged. Browser assets are committed, so Python is unnecessary to run the app. To reproducibly regenerate them from the pinned source using Python 3:

```sh
npm run assets
```

The converter is under `Studio/scripts/`; it does not replace or modify the native pipeline. Descriptor transforms capture the authored affine changes and normal conversion. These authored proportions establish no measured-human accuracy.

The new `src/patterns/template.json` is an original CC0 provisional construction, with a pinned source hash and generator version. This source license does not relicense a designer's project. Generated pattern/spec records preserve provenance; derived preview meshes are safely regenerated by the maintained adapter. No new third-party body assets or statistical datasets are added.

Pinned runtime dependency notices, including the BSD-3-Clause constrained triangulator poly2tri 1.5.0, ship with the application in `THIRD_PARTY_NOTICES.txt`. No solver binaries, restricted model weights or proprietary manufacturing examples are distributed.

## Focused verification

```sh
npm run typecheck
npm run build
npm test
npx playwright install chromium
npm run test:browser
```

Tests cover panel meshing, seam orientation, rigid/deformable provenance and stale rejection, public-package tampering/cross-language identities and bounded marker geometry. Browser journeys use the production app, actual WebGL geometry, downloads and IndexedDB. Set `ONYOU_RESEARCH_PYTHON=/tmp/onyou-research/bin/python` after installing both runner requirement files to include the actual IPC and MuJoCo journeys; they explicitly skip without the solver environment.

See [`Docs/ONYOU_STUDIO_GARMENT_DEVELOPMENT.md`](../Docs/ONYOU_STUDIO_GARMENT_DEVELOPMENT.md) for construction equations, provisional assumptions, migration/export semantics and the actual Goal 3 verification receipt. The historical [Goal 2 receipt](../Docs/ONYOU_STUDIO_FOUNDATION.md) is retained; native Goal 1 tests are not Studio evidence.

See the [unified candidate handoff](../Docs/ONYOU_NEXT_GENERATION_PLATFORM.md) for cross-product, simulation, manufacturing and research verification, with exact limitations.

See the [advanced candidate record](../Docs/ONYOU_ADVANCED_FITTING_AND_MANUFACTURING.md) for measured research, manufacturing, native and pilot evidence and outstanding gates.
