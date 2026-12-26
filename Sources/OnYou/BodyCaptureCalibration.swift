import Foundation
import simd

struct BodyCaptureCalibrationObservation {
  var observedAt: TimeInterval
  var meters: Double
  var targetWorld: SIMD3<Float>
  var cameraTransform: simd_float4x4
  var roll: Double
  var bounds: CGRect
  var frontFacing: Bool
  var trackingNormal: Bool
  var stationary: Bool
  var depthQuality: Double = 1
  var sourcePersonHeight: Double = 300
  var fullBody = true
  var clipped = false

  static let maximumRoll = 30 * Double.pi / 180

  var isValid: Bool {
    observedAt.isFinite && (0.2...5).contains(meters) &&
      depthQuality.isFinite && (0.4...1).contains(depthQuality) &&
      sourcePersonHeight.isFinite && sourcePersonHeight >= 240 && fullBody && !clipped &&
      simd_length_squared(targetWorld).isFinite &&
      simd_length_squared(cameraTransform.columns.0).isFinite &&
      simd_length_squared(cameraTransform.columns.1).isFinite &&
      simd_length_squared(cameraTransform.columns.2).isFinite &&
      simd_length_squared(cameraTransform.columns.3).isFinite &&
      abs(roll) <= Self.maximumRoll &&
      bounds.minX >= 0.01 && bounds.minY >= 0.01 && bounds.maxX <= 0.99 && bounds.maxY <= 0.99 &&
      bounds.width > 0 && bounds.height > 0 &&
      frontFacing && trackingNormal && stationary
  }
}

struct BodyCaptureBaseline {
  let radius: Double
  let targetWorld: SIMD3<Float>
  let cameraTransform: simd_float4x4

  // ARWorldTrackingConfiguration is gravity aligned. Only travel around the
  // locked target changes the azimuth, not pan, tilt, or subject rotation.
  func azimuth(from position: SIMD3<Float>) -> Double? {
    let start = SIMD2(cameraTransform.columns.3.x - targetWorld.x, cameraTransform.columns.3.z - targetWorld.z)
    let current = SIMD2(position.x - targetWorld.x, position.z - targetWorld.z)
    guard simd_length_squared(position).isFinite, simd_length_squared(start).isFinite,
          simd_length_squared(start) > 0.04, simd_length_squared(current) > 0.04 else { return nil }
    return atan2(Double(start.y * current.x - start.x * current.y), Double(simd_dot(start, current)))
  }
}

struct BodyCaptureCalibration {
  private(set) var progress = 0.0
  private(set) var baseline: BodyCaptureBaseline?
  private var startTime: TimeInterval?
  private var previous: BodyCaptureCalibrationObservation?
  private var stableFrames = 0
  private var latest: BodyCaptureCalibrationObservation?
  private var usedBadObservationGrace = false

  @discardableResult
  mutating func update(_ observation: BodyCaptureCalibrationObservation?, now: TimeInterval) -> Double {
    guard baseline == nil, now.isFinite, let observation, observation.isValid,
          observation.observedAt <= now, now - observation.observedAt <= 0.6 else {
      guard baseline == nil, !usedBadObservationGrace, progress > 0 else {
        resetProgress()
        return progress
      }
      usedBadObservationGrace = true
      latest = nil
      return progress
    }
    if let previous {
      let elapsed = observation.observedAt - previous.observedAt
      let movement = simd_distance(observation.targetWorld, previous.targetWorld)
      guard elapsed > 0, elapsed <= 0.6, movement <= 0.12,
            simd_length(observation.cameraTransform.columns.3 - previous.cameraTransform.columns.3) <= 0.10 else {
        resetProgress()
        return progress
      }
    } else {
      startTime = observation.observedAt
      stableFrames = 0
    }
    previous = observation
    latest = observation
    stableFrames += 1
    usedBadObservationGrace = false
    let elapsed = observation.observedAt - (startTime ?? observation.observedAt)
    progress = min(1, elapsed / 0.35, Double(stableFrames) / 3)
    return progress
  }

  func ready(now: TimeInterval) -> Bool {
    guard baseline == nil, progress >= 1, let latest else { return false }
    return now >= latest.observedAt && now - latest.observedAt <= 0.6
  }

  mutating func lockBaseline(now: TimeInterval) -> BodyCaptureBaseline? {
    guard ready(now: now), let latest else { return nil }
    let locked = BodyCaptureBaseline(radius: latest.meters, targetWorld: latest.targetWorld,
                                     cameraTransform: latest.cameraTransform)
    baseline = locked
    return locked
  }

  mutating func reset() {
    baseline = nil
    resetProgress()
  }

  private mutating func resetProgress() {
    progress = 0
    startTime = nil
    previous = nil
    latest = nil
    stableFrames = 0
    usedBadObservationGrace = false
  }
}
