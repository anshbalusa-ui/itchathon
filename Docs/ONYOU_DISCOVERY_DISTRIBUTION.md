# On You Discovery and Studio distribution

The flow is local: **Studio project → saved revision and size → preview and approve → export `.onyoudiscovery` → iOS Files → Discover**. The branch builds on the avatar visual-quality and garment verification work at `13b30d0`. It reuses Studio PR #35 (the stack containing #32–34), including the original Projects, revisions, pattern generation, manufacturing workspace, and consumer-preview export. The native app continues to validate the v1/v2 assets from PR #36. The internal retailer catalog remains separate: its mock listings are not authorized Discovery products and do not supply a verified garment surface.

## Try the exact Studio downloads

| File | What to do |
| --- | --- |
| [Field Tee](../DevelopmentAssets/OnYouDiscoveryDemo/Discovery-First.onyoudiscovery) | In **Discover → Import listing**, choose this file from Files. Save the piece with the bookmark. |
| [Harbor Tee](../DevelopmentAssets/OnYouDiscoveryDemo/Discovery-Second.onyoudiscovery) | Import this distinct, longer-hem garment. Swipe up in the 3D viewport or tap **Next**. Drag horizontally to rotate, pinch to zoom, or use **Front**, **Back**, and **Reset**. |
| [Field Tee revision 2](../DevelopmentAssets/OnYouDiscoveryDemo/Discovery-Update.onyoudiscovery) | Import to update the first piece in place; the bookmark stays with the listing. |
| [Field Tee withdrawal](../DevelopmentAssets/OnYouDiscoveryDemo/Discovery-Withdraw.onyoudiscovery) | Import to remove the first piece from **Explore**. **Saved** shows the withdrawal, without old geometry, until you unsave it. |

These are [real browser exports](../DevelopmentAssets/OnYouDiscoveryDemo/receipt.json) of two garments derived from the existing CC0 parametric template. Both use the bundled [CC0 reference body](../DevelopmentAssets/HumanShowcase/NOTICE.txt). The sample link uses `example.test`; it is not a live storefront. No samples are inserted into the app's store at launch. See [Studio's workflow](../Studio/README.md#distribute-to-native-discover) to create a publication from your own saved design.

At accessibility text sizes or in a short window, scroll the whole product card to reach its details and use the **Previous** and **Next** arrows to change products. The card still identifies the reference as nonpersonal.

## What transfers

A listing carries public brand and product information, one supported size, and the exact verified `.onyougarment` bytes. [The envelope contract](../Shared/Contracts/discovery-publication.schema.json) binds those bytes and the existing brand/product/size identity. Consumer exports exclude sewing patterns, design history, measurements, grading, and manufacturing files. Normal `.onyougarment` files still open in **Closet → Published garments** and do not count as Discovery approvals.

A higher revision updates the same stable listing; an exact reimport is idempotent, different bytes at the same revision conflict, and an older revision cannot undo a withdrawal. Import failures leave existing listings and bookmarks intact. Each recipient must import updates and withdrawals; there is no remote revocation or sync. Exported files and browser-local project backups should be kept separately. Integrity checks are not brand authentication or rights certification.

## Preview and device limits

The consumer preview uses the same Fit Model A, placement, and metric scale as the Studio preview. A listing authored for another reference shows **Incompatible preview** rather than rescaling or switching the body. The improved accepted-avatar pipeline remains in the **Body** tab. The scanner does not supply independently verified scale, anatomical orientation, registered standing pose, and a high-shoulder frame for the actual accepted scan. Discover therefore uses a labeled **Nonpersonal reference** and never claims personal placement. The illustrative shell can intersect the body.

The supported unit is one approved tee/size, not an outfit, fit recommendation, inventory check, or cloth simulation. Browser data is origin-local and subject to storage limits. No backend, brand accounts, payments, recommendations, or social features are required. Still manual: physical-iPhone/iCloud/AirDrop handoff, VoiceOver and Dynamic Type on device, memory/frame pacing across devices, real LiDAR registration, and physical fit.

## Verification

| Surface | Observed result |
| --- | --- |
| Studio typecheck, production build, focused publication unit tests | Build and typecheck passed; 6 tests passed. Vite reported its bundle-size warning. |
| Studio Chromium | 4 passed across the Discovery handoff, existing consumer publication, and saved-design authoring workflows. Re-export after editing the draft was byte-identical. |
| Native unit tests, Debug iPhone 17 simulator, iOS 26.5 | 39 passed: 8 Discovery, 17 garment, 14 avatar/viewport. |
| Native UI tests, same simulator | 3 passed: Explore/Saved, the full system Files handoff, and Body reference rendering/orbit/zoom. No skips. |

The native Files test imported both browser downloads, preserved the camera across swipe and button navigation, rejected the invalid digest and unsupported version, and preserved Saved after relaunch. Revision 2 updated Field Tee in place. Its withdrawal removed the viewport and the active asset; the Saved withdrawal survived another relaunch. The stored Harbor Tee garment matched the browser download's embedded bytes.

The native renderer test kept the same scene, camera, and body while alternating the original pattern-derived mesh and the existing [digitally sewn CC0 tee](ONYOU_PREPARED_GARMENT_MVP.md#native-files-re-verification). The 20 measured garment swaps took about 11 ms total on this simulator after loading the assets. This measures scene updates, not on-device FPS.

**Screenshots:** [Studio approval preview](DiscoveryEvidence/studio-approved-preview.jpg) · [Field Tee](DiscoveryEvidence/ios-field-tee.jpg) · [Harbor Tee after swipe](DiscoveryEvidence/ios-harbor-tee.jpg) · [Details](DiscoveryEvidence/ios-product-details.jpg) · [Saved after relaunch](DiscoveryEvidence/ios-saved.jpg) · [Withdrawal](DiscoveryEvidence/ios-withdrawn.jpg).

## Reproduce the verification

- Studio: from `Studio/`, run `npm ci`, `npx playwright install chromium`, `npm run typecheck`, and `npm run build`. Run `npm run test:browser -- discovery-workflow.spec.ts publication.spec.ts`. The discovery test saves the actual Downloads, their receipt, and a preview capture. The test account and designs contain no personal data.
- Native: run `DiscoveryPublicationTests` and `DiscoverySceneTests` alongside `PreparedGarmentTests`, `PublishedGarmentTests`, `OnYouTests`, and `AvatarScanTests`. The checked-in sewn tee is bundled as a unit-test resource. For `DiscoveryUITests/testStudioFilesDiscoverInspectSaveUpdateWithdrawAndRelaunch`, use a clean simulator app install and put the four browser downloads in the system Files provider. Add `Discovery-Bad-Hash.onyoudiscovery` with `asset.sha256` set to 64 zeros, and `Discovery-Unsupported.onyoudiscovery` with `schemaVersion` set to `99`. Do not place them in the app's store. Supply runner variables `TEST_RUNNER_ONYOU_DISCOVERY_FIRST_NAME`, `TEST_RUNNER_ONYOU_DISCOVERY_SECOND_NAME`, and `TEST_RUNNER_ONYOU_DISCOVERY_UPDATED_NAME` from the browser receipt.
- The scoped Debug simulator build used the Swift solver limits and `EXCLUDED_SOURCE_FILE_NAMES=BodyScanUXTests.swift` from the [garment verification](ONYOU_PREPARED_GARMENT_MVP.md#native-files-re-verification). No production source was excluded. Optimized Release was not rerun; the [scanner compiler blocker](ONYOU_AVATAR_VISUAL_QUALITY.md#verification-and-handoff) remains open.
