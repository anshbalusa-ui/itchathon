import simd
import XCTest
@testable import FitCheck

final class BodyCaptureTurnTests: XCTestCase {
  private let up = SIMD3<Float>(0, 1, 0)

  func testWalkingAroundStationarySubjectCompletesInEitherDirection() {
    let baseline = orbitBaseline()
    for direction in [-1, 1] {
      var turn = BodyCaptureTurn()
      var coverage = BodyCaptureCoverage()
      var result = turn.feedback(coverage: coverage)
      for step in 0...72 {
        let position = orbitPosition(degrees: direction * step * 5, around: baseline.targetWorld)
        result = observe(&turn, &coverage, yaw: baseline.azimuth(from: position),
                         at: 1 + Double(step) * 0.3, fullBody: step < 3)
        if result.captureComplete { break }
      }
      XCTAssertTrue(result.captureComplete)
      XCTAssertEqual(result.completedViews, Set(BodyCaptureView.allCases))
      XCTAssertEqual(turn.direction, direction)
      XCTAssertTrue(coverage.hasCoverage())
    }
  }

  func testIrregularOrbitRecoversAfterTrackingGapsInBothDirections() {
    let baseline = orbitBaseline()
    for direction in [-1, 1] {
      var turn = BodyCaptureTurn()
      var coverage = BodyCaptureCoverage()
      var time = 1.0
      var previousProgress = 0.0
      let path = Array(stride(from: 0, through: 360, by: 5)) +
        Array(stride(from: 357, through: 2, by: -5))
      for (index, angle) in path.enumerated() {
        time += index.isMultiple(of: 3) ? 0.22 : 0.40
        let signedAngle = Float(radians(angle * direction))
        let radius: Float = 1.35 + 1.2 * abs(sin(signedAngle * 0.72))
        let position = baseline.targetWorld +
          SIMD3(radius * sin(signedAngle), 0.3 * cos(2 * signedAngle), radius * cos(signedAngle))
        let trackingLost = [17, 18, 47].contains(index)
        let result = observe(&turn, &coverage, yaw: trackingLost ? nil : baseline.azimuth(from: position),
                             at: time, usable: !trackingLost, fullBody: angle <= 15)
        XCTAssertGreaterThanOrEqual(result.evidenceProgress, previousProgress)
        previousProgress = result.evidenceProgress
        if result.captureComplete { break }
      }
      XCTAssertEqual(previousProgress, 1, accuracy: 1e-6)
      XCTAssertTrue(coverage.hasCoverage())
      XCTAssertEqual(turn.direction, direction)
    }
  }

  func testVisitedCircuitDoesNotFinishWithoutDenseEvidenceAndDoesNotRequireReturningToFront() {
    var turn = BodyCaptureTurn()
    var coverage = BodyCaptureCoverage()
    var result = turn.feedback(coverage: coverage)
    for angle in stride(from: 0, through: 360, by: 5) {
      result = observe(&turn, &coverage, yaw: radians(angle), at: 1 + Double(angle) / 10,
                       usable: angle.isMultiple(of: 10), fullBody: angle <= 20)
    }
    XCTAssertFalse(result.captureComplete)
    XCTAssertLessThan(result.evidenceProgress, 1)
    XCTAssertEqual(coverage.evidence.photos, 36)
    XCTAssertFalse(result.missingAngles.isEmpty)

    turn.resetObservation()
    let time = 38.0
    for (index, angle) in stride(from: 95, through: 325, by: 10).enumerated() {
      XCTAssertTrue(coverage.record(sampleID: 100 + index, imageURL: imageURL(100 + index),
                                    azimuth: radians(angle), fullBody: false))
    }
    result = turn.update(yaw: radians(232), observedAt: time, now: time, usable: false, coverage: coverage)
    XCTAssertTrue(result.captureComplete)
    XCTAssertEqual(result.evidenceProgress, 1)
  }

  func testStrongerOverlappingFrameReplacesWithoutLosingCoverageOrFullBodyEvidence() {
    var coverage = BodyCaptureCoverage()
    for (index, angle) in [42, 52, 62].enumerated() {
      XCTAssertTrue(coverage.record(sampleID: index, imageURL: imageURL(index), azimuth: radians(angle),
                                    fullBody: index == 1, quality: 0.5))
    }
    let before = coverage.evidence
    let oldAngle = radians(52)
    XCTAssertNil(coverage.selection(azimuth: oldAngle, fullBody: false, quality: 1))
    XCTAssertNil(coverage.selection(azimuth: oldAngle, fullBody: true, quality: 0.51))
    XCTAssertNil(coverage.selection(azimuth: 49.5 * .pi / 180, fullBody: true, quality: 1))
    let bestAngle = radians(53)
    let selection = coverage.selection(azimuth: bestAngle, fullBody: true, quality: 0.8)
    XCTAssertEqual(selection, .replace(sampleID: 1))
    XCTAssertTrue(coverage.record(sampleID: 3, imageURL: imageURL(3), azimuth: bestAngle,
                                  fullBody: true, quality: 0.8, selection: .replace(sampleID: 1)))
    XCTAssertEqual(Set(coverage.viewpoints.map(\.sampleID)), [0, 2, 3])
    XCTAssertEqual(coverage.evidence.photos, before.photos)
    XCTAssertEqual(coverage.evidence.bins, before.bins)
    XCTAssertEqual(coverage.evidence.fullBodyPhotos, before.fullBodyPhotos)
    XCTAssertFalse(coverage.hasCoverage())
  }

  func testGuidanceIgnoresBriefFramingAndTrackingFluctuations() {
    var cue = BodyCaptureCue()
    let walk = "Keep walking slowly around them."
    let frame = "Fit the person from head to toe."
    let track = "Pause while the camera finds its position."
    XCTAssertEqual(cue.update(walk, now: 1), walk)
    XCTAssertEqual(cue.update(frame, now: 1.2), walk)
    XCTAssertEqual(cue.update(track, now: 1.4), walk)
    XCTAssertEqual(cue.update(walk, now: 1.6), walk)
    XCTAssertEqual(cue.update(frame, now: 1.8), walk)
    XCTAssertEqual(cue.update(frame, now: 2.2), walk)
    XCTAssertEqual(cue.update(frame, now: 2.4), frame)
    XCTAssertEqual(cue.update("Checking your scan…", now: 2.5, immediate: true), "Checking your scan…")
  }

  func testStandingAtFrontCannotFillCoverageByChangingHeightOrDistance() {
    let baseline = orbitBaseline()
    var turn = BodyCaptureTurn()
    var coverage = BodyCaptureCoverage()
    for step in 0..<72 {
      let position = baseline.targetWorld + SIMD3(0, Float(step) * 0.01, 1.8 + Float(step) * 0.01)
      let result = observe(&turn, &coverage, yaw: baseline.azimuth(from: position),
                           at: 1 + Double(step) * 0.3, fullBody: true)
      XCTAssertFalse(result.captureComplete)
    }
    XCTAssertEqual(coverage.viewpoints.count, 1)
    XCTAssertNil(turn.direction)
    XCTAssertNil(baseline.azimuth(from: baseline.targetWorld + up))
    XCTAssertNil(baseline.azimuth(from: SIMD3(.nan, 0, 0)))
  }

  func testMissingBackSectorKeepsAcceptedViews() {
    for direction in [1, -1] {
      var turn = BodyCaptureTurn()
      var coverage = BodyCaptureCoverage()
      var result = turn.feedback(coverage: coverage)
      for step in 0...72 {
        let angle = step * 5
        result = observe(&turn, &coverage, yaw: radians(direction * angle), at: 1 + Double(step) * 0.3,
                         usable: !(105...145).contains(angle), fullBody: step < 3)
      }
      XCTAssertFalse(result.captureComplete)
      XCTAssertTrue(turn.isRecovering)
      XCTAssertEqual(turn.direction, direction)
      let target = tryUnwrap(result.missingAngles.first)
      XCTAssertEqual(BodyCaptureCoverage.distance(target, radians(direction * 125)), 0, accuracy: 1e-6)
      XCTAssertTrue(result.missingAngles.allSatisfy {
        BodyCaptureCoverage.distance($0, radians(direction * 125)) <= radians(25)
      })
      let initialIDs = Set(coverage.viewpoints.map(\.sampleID))
      let initialViews = result.completedViews

      for step in 1...27 {
        let angle = step * 5
        result = observe(&turn, &coverage, yaw: radians(direction * angle), at: 1 + Double(step + 72) * 0.3,
                         usable: [110, 120, 135].contains(angle))
        if result.captureComplete { break }
      }
      XCTAssertTrue(result.captureComplete)
      XCTAssertTrue(initialViews.isSubset(of: result.completedViews))
      XCTAssertTrue(initialIDs.isSubset(of: Set(coverage.viewpoints.map(\.sampleID))))
      XCTAssertEqual(coverage.viewpoints.count - initialIDs.count, 3)
    }

    var coverage = BodyCaptureCoverage()
    for sampleID in 0..<60 {
      XCTAssertTrue(coverage.record(sampleID: sampleID, imageURL: imageURL(sampleID),
                                    azimuth: radians(sampleID * 6), fullBody: sampleID < 3))
    }
    var resumed = BodyCaptureTurn(direction: 1, recoveringAngles: [radians(120)])
    XCTAssertTrue(coverage.hasCoverage())
    XCTAssertFalse(resumed.feedback(coverage: coverage).captureComplete)
    let shifted = tryUnwrap(resumed.feedback(coverage: coverage).missingAngles.first)
    XCTAssertTrue(coverage.canRecord(azimuth: shifted))
    XCTAssertEqual(BodyCaptureCoverage.distance(shifted, radians(120)), radians(3), accuracy: 1e-6)
    resumed.resetObservation()
    for step in 0..<3 {
      let time = 1 + Double(step) * 0.3
      let feedback = resumed.update(yaw: shifted, observedAt: time, now: time, usable: true, coverage: coverage)
      XCTAssertFalse(feedback.captureComplete)
    }
    XCTAssertEqual(resumed.admissibleYaw, shifted)
    resumed.recorded(shifted + radians(1))
    XCTAssertFalse(resumed.feedback(coverage: coverage).captureComplete)
    XCTAssertTrue(coverage.record(sampleID: 60, imageURL: imageURL(60), azimuth: shifted, fullBody: false))
    resumed.recorded(shifted)
    XCTAssertTrue(resumed.feedback(coverage: coverage).captureComplete)
  }

  func testUncertainAndDiscontinuousPoseDoesNotFillCoverage() {
    var turn = BodyCaptureTurn()
    var coverage = BodyCaptureCoverage()
    _ = observe(&turn, &coverage, yaw: 0, at: 1, fullBody: true)
    _ = observe(&turn, &coverage, yaw: radians(5), at: 1.3, usable: false)
    XCTAssertEqual(tryUnwrap(turn.yawRate), radians(5) / 0.3, accuracy: 1e-6)
    XCTAssertNil(turn.admissibleYaw)
    _ = observe(&turn, &coverage, yaw: radians(10), at: 1.6)

    for (angle, observed, now) in [(190, 1.9, 1.9), (15, 2.0, 2.95), (15, 2.4, 2.3), (10, 1.6, 2.0)] {
      _ = turn.update(yaw: radians(angle), observedAt: observed, now: now, usable: true, coverage: coverage)
      XCTAssertNil(turn.admissibleYaw)
      XCTAssertNil(turn.yawRate)
    }
    _ = turn.update(yaw: nil, observedAt: 2.5, now: 2.5, usable: true, coverage: coverage)
    XCTAssertNil(turn.admissibleYaw)
    for (step, angle) in [60, 62, 64].enumerated() {
      let time = 3 + Double(step) * 0.3
      let result = observe(&turn, &coverage, yaw: radians(angle), at: time)
      XCTAssertFalse(result.captureComplete)
      XCTAssertEqual(coverage.viewpoints.count, step < 2 ? 2 : 3)
    }
    XCTAssertEqual(tryUnwrap(coverage.viewpoints.last?.azimuth), radians(64), accuracy: 1e-6)
    XCTAssertNil(turn.admissibleYaw)

    _ = turn.update(yaw: radians(112), observedAt: 3.7, now: 3.7, usable: true, coverage: coverage)
    XCTAssertNil(turn.yawRate)
    XCTAssertNil(turn.admissibleYaw)
    XCTAssertFalse(coverage.hasCoverage())
    XCTAssertFalse(coverage.viewpoints.contains { BodyCaptureCoverage.distance($0.azimuth, radians(30)) < radians(5) })
  }

  func testAlignedPosesMustSurroundSubject() {
    var coverage = BodyCaptureCoverage()
    var poses: [Int: BodyCaptureReconstructedPose] = [:]
    let baseline = orbitBaseline()
    for sampleID in 0..<72 {
      let position = orbitPosition(degrees: sampleID * 5, around: baseline.targetWorld)
      let angle = tryUnwrap(baseline.azimuth(from: position))
      XCTAssertTrue(coverage.record(sampleID: sampleID, imageURL: imageURL(sampleID),
                                    azimuth: angle, fullBody: sampleID < 4))
      // Native coordinates can be rotated and mirrored relative to the ARKit orbit.
      poses[sampleID] = nativePose(degrees: 33 - (sampleID == 1 ? 1 : sampleID * 5))
    }
    XCTAssertTrue(coverage.hasCoverage())
    if case .complete = coverage.alignedCoverage(poses: poses, rejectedIDs: []) {} else {
      XCTFail("Nearby native angles should not discard distinct source photos.")
    }
    if case .complete = coverage.alignedCoverage(poses: poses, rejectedIDs: [0]) {} else {
      XCTFail("The fitted offset should recover frontal zero if the first front sample was rejected.")
    }

    let rejected = Set(32...39)
    let retainedIDs = Set(poses.keys).subtracting(rejected)
    let retained = coverage.retaining(sampleIDs: retainedIDs)
    guard case .missingAngles(let targets) = coverage.alignedCoverage(poses: poses, rejectedIDs: rejected) else {
      return XCTFail("An aligned back gap should ask for new back views.")
    }
    XCTAssertFalse(targets.isEmpty)
    XCTAssertTrue(targets.allSatisfy { BodyCaptureCoverage.distance($0, .pi) <= radians(25) })
    XCTAssertTrue(targets.allSatisfy { retained.canRecord(azimuth: $0) })
    XCTAssertEqual(Set(retained.viewpoints.map(\.sampleID)), retainedIDs)

    let sparse = poses.filter { $0.key.isMultiple(of: 2) || $0.key == 3 }
    guard case .missingAngles(let extra) = coverage.alignedCoverage(poses: sparse, rejectedIDs: []) else {
      return XCTFail("Coherent native views below the photo floor should remain recoverable.")
    }
    let sparseCoverage = coverage.retaining(sampleIDs: Set(sparse.keys))
    XCTAssertFalse(extra.isEmpty)
    XCTAssertTrue(extra.allSatisfy { sparseCoverage.canRecord(azimuth: $0) })

    let frontOnly = poses.filter { $0.key < 10 || $0.key > 62 }
    let parallel = poses.mapValues { BodyCaptureReconstructedPose(translation: $0.translation,
                                                                 rotation: simd_quatf(angle: 0, axis: up)) }
    var unknown = poses
    unknown[999] = nativePose(degrees: 0)
    var invalid = poses
    invalid[0]?.translation.x = .nan
    for candidate in [frontOnly, parallel, unknown, invalid] {
      if case .invalid = coverage.alignedCoverage(poses: candidate, rejectedIDs: []) {} else {
        XCTFail("Invalid or front-only poses must not establish a turn.")
      }
    }
  }

  private func orbitBaseline() -> BodyCaptureBaseline {
    let subject = SIMD3<Float>(1.2, 1, -0.6)
    var transform = matrix_identity_float4x4
    transform.columns.3 = SIMD4(orbitPosition(degrees: 0, around: subject), 1)
    return BodyCaptureBaseline(radius: 2, targetWorld: subject, cameraTransform: transform)
  }

  private func orbitPosition(degrees: Int, around target: SIMD3<Float>) -> SIMD3<Float> {
    let angle = Float(radians(degrees))
    return target + SIMD3(2 * sin(angle), 0.2, 2 * cos(angle))
  }

  private func nativePose(degrees: Int) -> BodyCaptureReconstructedPose {
    let rotation = simd_quatf(angle: Float(radians(degrees)), axis: up)
    let target = SIMD3<Float>(0.1, 0.8, -0.3)
    return BodyCaptureReconstructedPose(translation: target + rotation.act(SIMD3(0, 0, 2)), rotation: rotation)
  }

  private func observe(_ turn: inout BodyCaptureTurn, _ coverage: inout BodyCaptureCoverage,
                       yaw: Double?, at time: Double, usable: Bool = true, fullBody: Bool = false) -> BodyCaptureTurnFeedback {
    _ = turn.update(yaw: yaw, observedAt: time, now: time, usable: usable, coverage: coverage)
    if let angle = turn.admissibleYaw, coverage.canRecord(azimuth: angle) {
      let sampleID = coverage.viewpoints.count
      XCTAssertTrue(coverage.record(sampleID: sampleID, imageURL: imageURL(sampleID), azimuth: angle, fullBody: fullBody))
      turn.recorded(angle)
    }
    return turn.feedback(coverage: coverage)
  }

  private func imageURL(_ sampleID: Int) -> URL {
    URL(fileURLWithPath: "/body-turn-fixture/\(sampleID).jpg")
  }

  private func radians(_ degrees: Int) -> Double {
    Double(degrees) * .pi / 180
  }

  private func tryUnwrap(_ value: Double?, file: StaticString = #filePath, line: UInt = #line) -> Double {
    XCTAssertNotNil(value, file: file, line: line)
    return value ?? .nan
  }
}
