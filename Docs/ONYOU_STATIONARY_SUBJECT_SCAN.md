# Stationary-subject scan: iPhone test checklist

The walk-around interaction in `b1da2f2` used RealityKit’s `ObjectCaptureSession`. That session is not reintroduced here. The current ARKit pipeline retains its guided preview, haptics, world-anchored outline, coverage rings, and textured reconstruction and save flow. Coverage now follows travel around the person instead of the person’s turn. The scanner’s [handoff to Aashu](https://github.com/anshbalusa-ui/itchathon/pull/31#issuecomment-8057487974) is on a separate feature branch; it does not change his branch.

## Test on a LiDAR iPhone

1. With the subject’s consent, clear a path around them and use even light. Open **On You Review → Body → Scan your body**. The subject stands still with arms slightly out. The helper holds the iPhone upright in front and frames head to toe. Confirm **Start scan** enables after a brief hold, and tapping it immediately gives walking instructions.
2. Walk slowly all the way around while keeping head and feet in view. Check that the outline stays centered on the person and that the rings progress for actual changes of viewpoint, not just panning or stepping straight forward or back. Repeat in the opposite direction on a separate attempt.
3. Briefly step too close or let the subject leave the frame. Confirm guidance signals the problem without resetting previously saved views, and that returning to a clear view resumes progress. Skip a sector on one attempt to check whether the missing-view prompt leads back to it.
4. Let capture finish. Inspect the real textured result from front, sides and back. Check that **Retake** and closing do not replace a previously accepted scan. Use **Use this scan**, relaunch, and confirm the same avatar reopens. Avoid sharing the scan itself without the subject’s consent.

## Verification

- On the iOS 26.5 simulator, 27 focused unit tests and both UI tests passed. The checks covered brief calibration and stale rejection, both orbit directions, stationary-phone rejection, missing-view recovery, spatial guidance and review rendering, and reopening a saved synthetic avatar.
- One simulator archive fixture returned no `PhotogrammetrySample`. The same test failed in the same way on the prior Discover build. The archive implementation was not changed.
- The Apple Development-signed Debug build installed over **On You Review** and CoreDevice launched it on the paired iPhone 17 Pro. No uninstall or data reset was performed.

## What is still unverified

A signed build or a running app does not establish capture success. Live ARKit/Vision timing, readiness, guide placement, haptics, missing-view recovery, reconstruction, and save/reopen with a real subject need this device pass. Metric accuracy, registration for personal garment placement, and real-world fit are separate checks. The existing reconstruction requirements for sharp, spaced, depth-backed views and the existing archive and save validation were not removed.
