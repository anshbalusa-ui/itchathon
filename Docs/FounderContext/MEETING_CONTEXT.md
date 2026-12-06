# OnYou — Shared Founder and Engineering Context

**Compiled:** 2026-12-06  
**Repository reviewed:** `anshbalusa-ui/itchathon`, `main` at `b3e0397eb6ac1ce8ab13b84e00a645e1a49a6e8c`.

This document consolidates the available OnYou meeting transcript, prior founder recaps, the consumer MVP discussion, and the current repository. It is a working context handoff, not a legal agreement or a claim that every idea below was approved.

## 1. What OnYou is

OnYou is a consumer and retailer clothing try-on platform built around a reusable 3D representation of a shopper's body.

A retailer or OnYou supplies a garment's real sewing pattern or technical garment package. OnYou converts that pattern into a 3D garment. A shopper scans their body once and can preview supported garments on their saved avatar.

The original commercial problem came from retail: shoppers sometimes order multiple sizes of the same garment to try them at home. Better pre-purchase visualization and, eventually, better fit guidance could reduce uncertainty and unnecessary orders. That outcome is a hypothesis, not a measured result.

There are two different product problems:

- **Visual try-on:** what the garment looks like on the shopper.
- **Fit simulation:** whether it is too tight, too loose, where it pulls, and how the physical material behaves.

The December 6 meeting explicitly treated these as separate. Visual appearance is the first demonstration target. Accurate physical fitting is harder and is not proven by a convincing render.

## 2. Founders and historical contributions

- **Aashutosh “Aashu” Vyas:** cofounder. Co-built the original FitCheck app; worked on iOS app/store/view integration, camera input, Body profile integration and physical-device verification. He directed the move toward a low-friction body scan and owns real-world camera testing in the latest division discussion.
- **Ansh Balusa:** cofounder. Historically owned the pure-Swift fit engine, models, geometry and tests, and built early scene-depth scanning work. The shared GitHub repository is under his account. The December 6 discussion assigns him the non-camera engineering workstream.
- **Ben (DARE Fashion):** cofounder, according to Aashu's founder update. He brought the retailer problem into the project. A real garment pattern/sample was discussed as an input. A DARE pilot, commercial terms, and Ben's ongoing operational responsibilities are not confirmed in the available notes.

This document's Aashu/Ansh split is the current working implementation split requested by Aashu. It does not assign Ben a new role or establish equity, titles, vesting, or legal ownership.

## 3. How the product evolved

### September — FitCheck / ITCHATHON

The first product focused on tops and compared three things: the shopper's body, a favorite shirt that already fits, and a candidate shirt. The body supplies physical constraints; the favorite shirt captures the shopper's preferred room and proportions. The early scope included manual measurements and separate chest, shoulder and length comparisons. It did not include visual try-on or a backend at that stage.

### October and early November — OnYou and visual try-on

The direction expanded from measurement comparison into a reusable body avatar and visual garment preview. LiDAR, Apple capture/depth APIs, and image-based depth estimation were explored. The prototype evolved to include a Body viewer, local scan storage, a Closet, shirt capture and an illustrative SceneKit try-on.

### November 17–19 — consumer plus enterprise

The founder direction expanded to both consumers and retailers. The envisioned retailer flow is: supply a garment pattern or technical package → OnYou digitally assembles the garment → the garment is associated with the right product/size → consumers preview it on their saved body model.

The envisioned consumer experiences include:
- Try an item discovered online on an existing saved avatar.
- Open a store's OnYou catalog in person, potentially through QR/NFC.
- Reuse a body scan rather than scanning again for every garment.
- Let store staff help a new shopper get their first scan.

These are product directions, not shipped integrations. Amazon, Levi's and Gap were examples, not confirmed partners. DARE was discussed as a possible source of a first garment, not a confirmed pilot.

### November 25 — narrow consumer MVP

The consumer MVP discussion narrowed the first proof to one flow: scan with a helper, review and save the avatar, then try on one real garment. It explicitly said to assume the pattern is already available and not to wait for the enterprise upload system. The proposed pattern should be stitched outside the consumer app, then bundled as a ready-to-render 3D asset.

That discussion excluded an enterprise portal, a pattern upload backend, heat maps, fit predictions and broad marketplace functionality from the first proof.

### December 6 — latest meeting decisions

The latest transcript is included verbatim in [MEETING_TRANSCRIPT_LATEST.md](MEETING_TRANSCRIPT_LATEST.md). The clearest decisions and priorities are:

1. **Body scanning is the highest priority.** Keep improving the existing LiDAR approach first.
2. **Use helper-assisted capture first.** A helper holds the phone steady while the person turns. This avoids requiring a tripod, repeated phone repositioning, or a second person walking around the subject.
3. **Preserve the 3D bounding-box/framing experience and haptics.** The team specifically liked the earlier 3D box and overall scanning UI.
4. **Spoken guidance can exist as a lightweight beta**, but should not become a separate major project.
5. **If LiDAR reaches a quality ceiling, investigate image-based depth estimation.** This is a fallback experiment, not a decision to replace LiDAR now.
6. **The second major priority is pattern → digital garment → garment on person.** Use the real supplied pattern rather than generating a lookalike from a product photo.
7. **Heat maps and detailed fit simulation come later.**
8. Accounts and some account/backend functionality were discussed as possible MVP additions. Their exact scope is not settled: the November 25 consumer brief explicitly proposed an offline first proof without accounts or backend, while the December 6 meeting raised basic account creation as an easy addition. Do not assume a production authentication backend is already agreed or build one without confirming the intended scope.

## 4. Current working MVP

The MVP is a narrow proof of the following sequence:

1. A helper holds a supported LiDAR iPhone steady and frames the full person.
2. The person turns slowly in place while the app captures usable views.
3. The app reconstructs the person's actual clothed surface into a textured 3D avatar.
4. The user reviews, rotates and accepts the avatar, or retakes the scan.
5. One real garment pattern is digitally assembled outside the consumer app into a 3D garment asset.
6. The app loads that asset and displays it on the same person's saved avatar.
7. The user can rotate and inspect the visual preview.

The first supported garment should be one supplied shirt/T-shirt pattern and one known size. The blue garment/pattern was mentioned in the meeting; confirm that it is the actual sample and that the correct pattern, size and physical garment are available.

The consumer app should consume a prepared garment asset. It should not need to understand the sewing-pattern stitching process. Later, a backend or retailer system can deliver the same kind of prepared asset.

### Scanning UX

- Helper-assisted capture is the first target; solo/tripod scanning is not a release requirement.
- Keep the phone steady while the person turns.
- Show a clear full-body framing guide and restore the 3D bounding-box treatment the founders liked.
- Give one instruction at a time, such as moving back or showing the feet.
- Progress should reflect accepted usable views, not elapsed time alone.
- Keep pause, cancel, retake and recovery behavior clear.
- Use haptics for readiness, correction and completion. Spoken cues are optional beta guidance.
- Review the actual reconstruction before replacing the saved avatar. A failed retake must not destroy the last good scan.

### Garment path

- Start with one real sewing pattern and one size.
- Use an existing garment-design/stitching tool or assisted workflow for the first garment; do not build a cloth-physics engine for the MVP.
- Export a real 3D garment asset, preferably a textured USDZ if that fits the native pipeline.
- Include explicit units, axis/orientation, origin, reference pose, size, material metadata where known, asset version and integrity hash.
- Load the exact asset in the iOS app and place it on the saved personal avatar.
- Label the result **Visual preview**. Do not present it as a size recommendation or verified fit.

## 5. What exists in the current GitHub main branch

**Baseline:** `main` at `b3e0397` (commit message: “Rework camera-guided body and garment scans”). The customer-facing app name is **On You**; the Swift module/scheme still uses **FitCheck**.

### Body scanning and avatar

The current README describes:
- ARKit RGB and LiDAR scene-depth capture.
- Vision-based person tracking/masking.
- A stationary-phone workflow in which a helper frames and holds the phone while the person turns.
- On-device photogrammetry and textured USDZ reconstruction.
- A rotatable avatar review, retake/use actions, and protected local storage.
- Capture admission checks including at least 60 distinct-angle images, 32 of 36 angular sectors, no angular gap over 20 degrees, and three confidently framed front-region photos.

These are software acceptance gates, not proof of real-world measurement accuracy. The current body scan captures the clothed visible surface. It cannot directly observe anatomy hidden by clothing.

### Closet and current try-on

The current app has a local Closet flow, photo import and a separate flat-shirt capture path for supported short-sleeved shirts. The current try-on implementation uses the saved avatar plus a shirt photo, observed landmarks and depth-backed shirt dimensions to construct an illustrative garment shell.

The current try-on view itself describes the result as illustrative. It states that fit and pressure are not verified, fabric stretch and movement are not simulated, and the plain rear is inferred. This is not yet the pattern-derived garment flow required by the new MVP.

### Important gaps recorded in the repository

See [BODY_SCAN_AUDIT.md](../BODY_SCAN_AUDIT.md):
- The saved scan does not currently provide independently validated chest, waist, hip or anatomical measurements.
- Deriving a height scale from the reconstructed mesh does not independently validate that height.
- Person movement and loose clothing can compromise photogrammetry.
- Angular coverage does not prove complete anatomical surface coverage.
- The current shirt path supports a limited garment type and has no fabric stretch/drape model.
- Physical repeatability, independent measurement comparisons and real-world fit validation remain outstanding.

See [README.md](../../README.md) for the current app workflow and constraints, and [TRYON_DRAPING_SCAN_PERFORMANCE_HANDOFF.md](../TRYON_DRAPING_SCAN_PERFORMANCE_HANDOFF.md) for the current try-on implementation notes.

## 6. Other GitHub work that is not in main

As checked on 2026-12-06, PRs #29–#35 were open drafts, not merged into `main`:

- [#29 — stationary scanning](https://github.com/anshbalusa-ui/itchathon/pull/29): self-start, speech and view-quality gates.
- [#30 — On You foundation](https://github.com/anshbalusa-ui/itchathon/pull/30): scanner/foundation consolidation and platform roadmap.
- [#31 — scan lifecycle hardening](https://github.com/anshbalusa-ui/itchathon/pull/31): pause, cancellation and stale camera callback ownership.
- [#32 — Studio foundation](https://github.com/anshbalusa-ui/itchathon/pull/32): local-first T-shirt development environment.
- [#33 — parametric T-shirt development](https://github.com/anshbalusa-ui/itchathon/pull/33): garment construction work in Studio.
- [#34 — unified platform](https://github.com/anshbalusa-ui/itchathon/pull/34): shared garment contracts and Studio-to-native preview integration.
- [#35 — fitting/manufacturing research](https://github.com/anshbalusa-ui/itchathon/pull/35): further fitting and manufacturing experiments.

The `integration/onyou-unified-platform` and `feature/onyou-advanced-fitting-manufacturing` branches contain additional garment contracts, Studio work and research. They are not the current integrated `main` baseline. Inspect and selectively reuse them; do not assume they are shipping code or merge them wholesale.

## 7. Future direction — not MVP scope

The meetings also explored:
- More accurate fit simulation and regional tight/loose heat maps.
- Better body-under-clothing estimation.
- Fabric-specific drape, stiffness, stretch and movement.
- Rain/water behavior on technical outerwear.
- A visual Closet with garments on the avatar.
- Outfit browsing, recommendations and product discovery.
- In-app purchase or retailer handoff.
- Sharing previews to social platforms.
- Store catalog entry through QR/NFC and online product links.
- Retailer pattern/catalog ingestion and enterprise tools.

These are future directions. They should not delay the first end-to-end garment-on-person demonstration.

## 8. Unresolved decisions and assumptions

- Does the first public MVP include accounts, or is the first proof local/offline?
- If accounts are included, is the first deliverable only onboarding UI, or real authentication and cloud persistence?
- Which exact pattern, physical garment, size and material will be used for the first demonstration?
- Which pattern file format and stitching tool will be used?
- What garment package format and coordinate convention will the native app accept?
- How should a pattern-derived garment be aligned to the personal avatar?
- How many rotations are needed for reliable reconstruction on real devices?
- What real-world conditions are supported (lighting, distance, room size, clothing)?
- What evidence is required before making claims about height, measurements, fit or size recommendations?
- Is DARE the first pilot? No pilot agreement is established in the available records.

## 9. Source trail and evidence boundaries

Primary context used:
- [Latest meeting transcript](MEETING_TRANSCRIPT_LATEST.md), source file received 2026-12-06.
- The November 25 consumer MVP discussion, including the instruction to assume the pattern is already available and focus on the consumer app.
- The November 19 founder update and November 17 project-context export available in the OnYou project history.
- Current repository `README.md`, `Docs/BODY_SCAN_AUDIT.md`, `Docs/ONYOU_FINAL_GAP_AUDIT.md`, `Docs/TRYON_DRAPING_SCAN_PERFORMANCE_HANDOFF.md`, current source files and PR status.

The December 6 transcript has no speaker labels and appears to be speech-to-text; preserve ambiguity where attribution is unclear. The full November 17 founder-call transcript was not available in the reviewed materials; that period is represented by founder recaps and project-context notes, not invented verbatim minutes.

When reporting progress, distinguish:
- **Implemented in main** — code is on the current main branch.
- **Implemented on an unmerged branch/PR** — code exists but is not in main.
- **Tested with fixtures/simulator** — does not prove physical capture or real-world fit.
- **Physically validated** — only when a real device/person/garment test was actually run and recorded.
- **Proposed/future** — discussed but not implemented or committed as an MVP requirement.
