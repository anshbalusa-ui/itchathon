import Foundation

enum BodyCaptureView: Int, CaseIterable, Sendable {
  case front, firstSide, back, secondSide

  var title: String {
    switch self {
    case .front: "Front"
    case .firstSide: "Side"
    case .back: "Back"
    case .secondSide: "Other side"
    }
  }

  static func nearest(to yaw: Double, direction: Int) -> Self {
    guard yaw.isFinite else { return .front }
    let angle = BodyCaptureCoverage.normalized(direction < 0 ? -yaw : yaw)
    return allCases[Int((angle / (.pi / 2)).rounded()) % allCases.count]
  }
}

struct BodyCaptureTurnFeedback: Sendable {
  var completedViews: Set<BodyCaptureView>
  var missingAngles: [Double]
  var instruction: String
  var captureComplete: Bool
  var evidenceProgress: Double
}

struct BodyCaptureTurn {
  private static let maximumAge = 0.9
  private static let maximumRate = 85 * Double.pi / 180
  private static let maximumJump = 35 * Double.pi / 180
  private static let frontWindow = 15 * Double.pi / 180
  private static let targetWindow = 8 * Double.pi / 180
  private static let tolerance = BodyCaptureCoverage.angleTolerance

  private struct Pose {
    let yaw: Double
    let time: TimeInterval
  }

  private(set) var direction: Int?
  private(set) var admissibleYaw: Double?
  private(set) var yawRate: Double?
  private(set) var isRecovering: Bool
  private var requestedAngles: [Double] = []
  private var admittedRequest = false
  private var startedAt: TimeInterval?
  private var lastTimestamp: TimeInterval?
  private var lastPose: Pose?
  private var needsReacquisition = false
  private var candidate: (last: Pose, count: Int)?
  private var travel = 0.0

  init(direction: Int? = nil, recoveringAngles: [Double] = []) {
    self.direction = direction == -1 || direction == 1 ? direction : nil
    isRecovering = !recoveringAngles.isEmpty
    for angle in recoveringAngles where angle.isFinite {
      let angle = BodyCaptureCoverage.normalized(angle)
      if requestedAngles.allSatisfy({ BodyCaptureCoverage.distance(angle, $0) >= BodyCaptureCoverage.duplicateAngle - Self.tolerance }) {
        requestedAngles.append(angle)
      }
    }
  }

  var currentAzimuth: Double? { lastPose?.yaw }

  mutating func resetObservation() {
    lastTimestamp = nil
    losePose()
  }

  mutating func update(yaw: Double?, observedAt: TimeInterval, now: TimeInterval,
                       usable: Bool, coverage: BodyCaptureCoverage) -> BodyCaptureTurnFeedback {
    admissibleYaw = nil
    admittedRequest = false
    yawRate = nil
    observe(yaw: yaw, observedAt: observedAt, now: now)
    if let pose = lastPose {
      if startedAt == nil { startedAt = pose.time }
      if abs(travel) >= 340 * .pi / 180 ||
          (startedAt.map({ pose.time - $0 >= 45 }) == true && !coverage.viewpoints.isEmpty) {
        isRecovering = true
      }
    }

    let result = feedback(coverage: coverage)
    if usable, !result.captureComplete, let yaw = lastPose?.yaw {
      // A redundant angle may still replace a weaker photo. Tracking and
      // image evidence are scored separately; only the writer can commit either.
      admissibleYaw = yaw
      if !requestedAngles.isEmpty, let target = result.missingAngles.first {
        admittedRequest = BodyCaptureCoverage.distance(yaw, target) <= Self.targetWindow + Self.tolerance
      }
    }
    return result
  }

  mutating func recorded(_ yaw: Double, addedView: Bool = true) {
    guard yaw.isFinite, let admissibleYaw,
          BodyCaptureCoverage.distance(yaw, admissibleYaw) <= Self.tolerance else { return }
    if addedView && admittedRequest { requestedAngles.removeFirst() }
    self.admissibleYaw = nil
    admittedRequest = false
  }

  func feedback(coverage: BodyCaptureCoverage) -> BodyCaptureTurnFeedback {
    let evidence = coverage.evidence
    let complete = requestedAngles.isEmpty && evidence.complete
    let views = complete ? Set(BodyCaptureView.allCases) : completedViews(coverage: coverage)
    let targets = !complete && isRecovering ? recoveryTargets(coverage: coverage) : []
    let instruction: String
    if complete {
      instruction = "Capture complete."
    } else if let target = targets.first {
      let view = BodyCaptureView.nearest(to: target, direction: direction ?? 1)
      if let current = lastPose?.yaw {
        let delta = BodyCaptureCoverage.signed(target - current)
        if abs(delta) <= 2 * .pi / 180 {
          instruction = view == .front && evidence.fullBodyPhotos < BodyCaptureCoverage.minimumFullBodyPhotos
            ? "Hold here with their face and both feet visible."
            : "Hold here for the \(view.title.lowercased()) view."
        } else {
          let side = delta > 0 ? "right" : "left"
          instruction = "Walk to your \(side) for the \(view.title.lowercased()) view."
        }
      } else {
        instruction = "Next: \(view.title.lowercased()) view."
      }
    } else if isRecovering {
      instruction = "Keep walking slowly to capture more clear views."
    } else if direction == nil {
      instruction = "Walk around them slowly. They stay still."
    } else {
      instruction = "Keep walking slowly around them."
    }
    return BodyCaptureTurnFeedback(completedViews: views, missingAngles: targets, instruction: instruction,
                                   captureComplete: complete, evidenceProgress: complete ? 1 : evidence.progress)
  }

  private func recoveryTargets(coverage: BodyCaptureCoverage) -> [Double] {
    guard let target = requestedAngles.first else { return coverage.missingAngles() }
    if coverage.canRecord(azimuth: target) { return requestedAngles }
    var closest: Double?
    var closestDistance = Self.targetWindow + Self.tolerance
    for view in coverage.viewpoints {
      let gap = BodyCaptureCoverage.duplicateAngle
      for angle in [view.azimuth - gap, view.azimuth + gap] {
        let distance = BodyCaptureCoverage.distance(angle, target)
        if distance < closestDistance, coverage.canRecord(azimuth: angle) {
          closest = BodyCaptureCoverage.normalized(angle)
          closestDistance = distance
        }
      }
    }
    // Keep the requested region even when its exact center is occupied.
    var targets = requestedAngles
    if let closest { targets[0] = closest }
    return targets
  }

  private func completedViews(coverage: BodyCaptureCoverage) -> Set<BodyCaptureView> {
    var bins = [UInt64](repeating: 0, count: BodyCaptureView.allCases.count)
    for viewpoint in coverage.viewpoints {
      let view = BodyCaptureView.nearest(to: viewpoint.azimuth, direction: direction ?? 1)
      bins[view.rawValue] |= 1 << BodyCaptureCoverage.bin(viewpoint.azimuth)
    }
    return Set(BodyCaptureView.allCases.filter { bins[$0.rawValue].nonzeroBitCount >= 8 })
  }

  private mutating func losePose() {
    lastPose = nil
    candidate = nil
    admissibleYaw = nil
    admittedRequest = false
    yawRate = nil
    needsReacquisition = true
  }

  private mutating func observe(yaw: Double?, observedAt: TimeInterval, now: TimeInterval) {
    guard observedAt.isFinite, now.isFinite, observedAt <= now, now - observedAt <= Self.maximumAge,
          lastTimestamp.map({ observedAt > $0 }) ?? true else { losePose(); return }
    lastTimestamp = observedAt
    guard let yaw, yaw.isFinite else { losePose(); return }
    let pose = Pose(yaw: BodyCaptureCoverage.normalized(yaw), time: observedAt)
    if let old = lastPose {
      if let delta = Self.continuousDelta(from: old, to: pose) {
        accept(pose, delta: delta, elapsed: pose.time - old.time)
        return
      }
      losePose()
    } else if !needsReacquisition, BodyCaptureCoverage.distance(pose.yaw, 0) <= Self.frontWindow {
      accept(pose, delta: 0, elapsed: 1)
      return
    }

    // After a break or tracking jump, require successive compatible poses at
    // the new location. Do not bridge the jump or invent views along it.
    if let candidate, let delta = Self.continuousDelta(from: candidate.last, to: pose) {
      if candidate.count >= 2 {
        accept(pose, delta: delta, elapsed: pose.time - candidate.last.time)
      } else {
        self.candidate = (pose, candidate.count + 1)
      }
    } else {
      needsReacquisition = true
      candidate = (pose, 1)
    }
  }

  private static func continuousDelta(from earlier: Pose, to later: Pose) -> Double? {
    let elapsed = later.time - earlier.time
    let delta = BodyCaptureCoverage.signed(later.yaw - earlier.yaw)
    guard elapsed > 0, elapsed <= maximumAge, abs(delta) <= maximumJump + tolerance,
          abs(delta) <= maximumRate * elapsed + tolerance else { return nil }
    return delta
  }

  private mutating func accept(_ pose: Pose, delta: Double, elapsed: TimeInterval) {
    lastPose = pose
    yawRate = delta / elapsed
    needsReacquisition = false
    candidate = nil
    travel += delta
    if direction == nil, abs(travel) >= Self.frontWindow - Self.tolerance {
      direction = travel > 0 ? 1 : -1
    }
  }
}

// Display timing is independent of the frame gate: reject a bad frame immediately,
// but only interrupt the operator when the same correction survives several frames.
struct BodyCaptureCue {
  private var displayed: String?
  private var pending: (text: String, since: TimeInterval)?

  mutating func update(_ text: String, now: TimeInterval, immediate: Bool = false) -> String {
    guard let displayed, !immediate else {
      self.displayed = text
      pending = nil
      return text
    }
    if text == displayed {
      pending = nil
    } else if let pending, pending.text == text {
      if now - pending.since >= 0.45 {
        self.displayed = text
        self.pending = nil
        return text
      }
    } else {
      pending = (text, now)
    }
    return displayed
  }
}
