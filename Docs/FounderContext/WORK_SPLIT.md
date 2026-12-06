# OnYou — Founder Work Split

**Working allocation:** 2026-12-06  
**Purpose:** Give Aashu and Ansh clear, parallel ownership with tangible deliverables. This is an implementation split, not a hierarchy or a legal assignment of founder roles.

The December 6 meeting established the practical boundary: Aashu handles real-world camera testing; Ansh handles engineering work that does not require that physical testing. The workstreams below keep most implementation independent and define one small interface handoff.

## Aashu — Body capture, avatar and end-to-end consumer flow

### 1. Body scanner
- Own the existing ARKit/LiDAR capture path and its real-device behavior.
- Make the helper-held-phone workflow reliable: helper frames and holds the phone steady; the person turns.
- Improve person framing, full-body visibility, accepted-view coverage and missing-view recovery.
- Restore the anchored 3D bounding-box treatment the founders liked.
- Keep pause, cancel, retake and failure recovery predictable.
- Tune haptics for ready, correction and completion. Spoken cues can remain a lightweight beta.

### 2. Avatar output
- Own the reconstruction result produced from the real scan.
- Inspect mesh completeness, texture, orientation, scale and visible defects.
- Finish the review flow: rotate, zoom, retake or accept.
- Preserve the previous saved avatar if a new scan fails or is cancelled.
- Ensure the accepted avatar survives app relaunch and is the actual personal scan, not a sample model.

### 3. Physical validation
- Run real scans on supported LiDAR iPhones.
- Test different people, clothing, lighting, distances and ordinary room sizes, including tighter spaces.
- Record first-attempt completion, total scan time, retakes, missing regions, reconstruction failures and visual defects.
- Compare estimated height/scale against an independent reference. Report the error; do not assume that a plausible mesh is accurate.
- Keep a small reproducible test log with device/iOS version, conditions, outcome and failure notes.

### 4. Personal-avatar try-on integration
- Connect the accepted personal avatar to the garment asset interface agreed with Ansh.
- Own the body-side alignment: avatar scale, coordinate frame and the body attachment/reference information needed for placement.
- Integrate the garment into the same personal-avatar scene.
- Make sure the preview is using the actual saved scan and the actual supplied garment asset.
- Show a clear failure state if placement or compatibility fails. Never silently substitute a generic avatar or the existing photo-derived shirt shell.

### 5. Depth-model fallback research
- Keep LiDAR as the primary implementation.
- If repeated physical tests show a real quality ceiling, benchmark image-based depth estimation against the same subjects and conditions.
- Recommend a switch only with measured evidence; do not replace the current pipeline just because a newer model exists.

**Aashu deliverables:** reliable real-device scan flow, saved personal avatar, physical scan evidence, body-side placement integration, and a working end-to-end consumer journey.

## Ansh — Pattern-to-garment pipeline and native garment experience

### 1. First pattern-derived garment
- Use the supplied real shirt/T-shirt pattern and confirm the exact size and matching physical sample.
- Use an existing garment-design/stitching tool or a small assisted workflow to assemble the 2D pattern pieces into a real 3D garment.
- Do not generate a substitute garment from a product photograph.
- Produce one complete garment in one size first. Keep the original pattern/source files controlled and do not publish retailer-confidential pattern material.

### 2. Garment asset package
- Define and produce the native-ready garment package.
- Include the 3D mesh, textures and known material properties.
- Record units, coordinate axes, origin, orientation, reference pose, garment category, size, asset version and integrity hash.
- Include explicit placement/reference anchors where the conversion tool can provide them.
- Export a textured USDZ or another format agreed with Aashu after a quick compatibility check.

### 3. iOS garment asset loading
- Build a self-contained loader for the prepared garment package.
- Validate required files, version, units, orientation and integrity before rendering.
- Handle missing textures, unsupported versions and malformed assets with actionable errors.
- Bundle the first garment locally so the consumer MVP does not depend on an enterprise upload service or backend.

### 4. Garment preview experience
- Build a standalone garment preview using the existing native rendering stack.
- Show the exact garment asset on a standard reference body while personal-avatar integration is developed separately.
- Add rotate, zoom, front/back inspection and show/hide controls.
- Clearly label this as a visual preview; do not imply physical fit validation.

### 5. Verification and handoff
- Add tests for package parsing, missing assets, invalid hashes, unit conversion, orientation and unsupported versions.
- Provide one known-good garment package as a repeatable test fixture.
- Document the pattern-to-3D conversion steps so another person can reproduce the asset.
- Keep the garment loader and preview module independently testable.

**Ansh deliverables:** one real pattern converted into a reusable 3D garment, a validated asset package, a native loader, a standalone garment preview, and tests/documentation for that pipeline.

## One shared interface agreement

Before implementation diverges, agree on a short garment-to-avatar contract:

- World units and coordinate axes.
- Garment origin and reference pose.
- Which garment anchors are available.
- Which avatar reference frame and scale the consumer app exposes.
- Package version and integrity metadata.

Aashu owns the personal-avatar/body-side information. Ansh owns the garment package and garment-side information. Once this contract is agreed, the two workstreams can proceed independently.

## Joint acceptance test

The MVP is demonstrated when:
1. A real person completes a scan on a supported LiDAR iPhone.
2. The actual reconstructed avatar is accepted and saved.
3. One real supplied pattern has been assembled into a 3D garment.
4. The app loads that exact garment asset onto that same person's saved avatar.
5. The user can inspect the visual preview from multiple angles.

The result is a **visual try-on**. Heat maps, pressure, fabric movement, size recommendations and verified physical fit are later work.

## Scope notes

- Accounts/backend were mentioned in the December 6 meeting but were not fully specified. The earlier narrow consumer MVP discussion explicitly proposed an offline proof. Keep account/backend work out of the critical path until the founders confirm whether it belongs in this build.
- Enterprise pattern upload, retailer catalog integration, checkout, multi-garment catalogs and multi-size support are not required for the first proof.
- Keep code ownership separated by files/modules where possible. Coordinate only on the garment/avatar interface and the final integration test.
