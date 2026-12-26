# Stationary-subject scan: iPhone test checklist

The walk-around interaction in `b1da2f2` used RealityKit’s `ObjectCaptureSession`. That session is not reintroduced here. The current ARKit pipeline retains its guided preview, haptics, world-anchored outline, coverage rings, and textured reconstruction and save flow. Coverage now follows travel around the person instead of the person’s turn. The scanner’s [handoff to Aashu](https://github.com/anshbalusa-ui/itchathon/pull/31#issuecomment-8057487974) is on a separate feature branch; it does not change his branch.

## Test on a LiDAR iPhone

1. With the subject’s consent, clear a path around them and use even light. Open **On You Review → Body → Scan your body**. The subject stands still with arms slightly out. The helper holds the iPhone upright in front and frames head to toe. Confirm **Start scan** enables after a brief hold, and tapping it immediately gives walking instructions.
2. Walk slowly around while keeping head and feet in view. Follow a clear path rather than trying to stay at a fixed distance. Check that the guide stays centered and progress reflects saved views, not panning or walking straight toward the person. Repeat in the opposite direction on a separate attempt.
3. Briefly step too close or let the subject leave the frame. Confirm guidance signals the problem without resetting previously saved views, and that returning to a clear view resumes progress. Skip a sector on one attempt to check whether the missing-view prompt leads back to it.
4. Let capture finish. Inspect the real textured result from front, sides and back. Check that **Retake** and closing do not replace a previously accepted scan. Use **Use this scan**, relaunch, and confirm the same avatar reopens. Avoid sharing the scan itself without the subject’s consent.

## What to look for

- Capture should advance with clear photos at different walking distances, in either direction. It does not require a return to the starting position. A normal indoor scan should aim for 30–60 seconds of capture, excluding reconstruction.
- A missed view should show which part of the person to capture and keep previously accepted coverage visible. If the spatial ring drops during a tracking pause, the screen progress remains available. Use the close button to discard a draft without changing your saved avatar.
- On a Debug build, note the **Build** identifier on the scanner screen. `ScannerCapture` in the device console reports only aggregate rejection counts and coverage requirements; do not share scan images.

## What is still unverified

A signed build or a running app does not establish capture success. Live ARKit/Vision timing, readiness, guide placement, haptics, missing-view recovery, reconstruction, and save/reopen with a real subject need this device pass. Metric accuracy, registration for personal garment placement, and real-world fit are separate checks. The existing reconstruction requirements for sharp, spaced, depth-backed views and the existing archive and save validation were not removed.
