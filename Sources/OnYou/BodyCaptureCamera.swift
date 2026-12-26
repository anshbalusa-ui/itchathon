import ARKit
import AVFoundation
import Foundation
import OSLog
import SceneKit
import SwiftUI
import UIKit
import simd

struct BodyCaptureUpdate {
  var calibrationProgress: Double
  var calibrated: Bool
  var observedAt: TimeInterval?
  var completedViews: Set<BodyCaptureView>
  var missingAngles: [Double]
  var direction: Int
  var captureComplete: Bool
  var evidenceProgress: Double
  var instruction: String
  var guide: BodyCaptureGuideState? = nil
}

struct BodyCaptureCamera: UIViewControllerRepresentable {
  let directory: URL
  var seed: BodyCaptureArchive? = nil
  var missingAngles: [Double] = []
  let onReady: (BodyCaptureController) -> Void
  let onUpdate: (BodyCaptureUpdate) -> Void
  let onFinished: (BodyCaptureArchive) -> Void
  let onFailure: (Error) -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeUIViewController(context: Context) -> BodyCaptureHostViewController {
    BodyCaptureHostViewController(directory: directory, seed: seed, missingAngles: missingAngles,
                                  onReady: onReady, onUpdate: onUpdate,
                                  onFinished: onFinished, onFailure: onFailure)
  }

  func updateUIViewController(_ controller: BodyCaptureHostViewController, context: Context) {
    controller.setReduceMotion(reduceMotion)
  }

  static func dismantleUIViewController(_ controller: BodyCaptureHostViewController, coordinator: ()) {
    controller.controller?.stop()
  }
}

@MainActor
final class BodyCaptureController {
  nonisolated static let supported = ARWorldTrackingConfiguration.isSupported &&
    ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
  nonisolated static let maximumPhotos = 120

  private weak var runtime: BodyCaptureRuntime?

  fileprivate init(runtime: BodyCaptureRuntime) { self.runtime = runtime }

  func startScanning() async -> Bool {
    guard let runtime else { return false }
    return await runtime.startScanning()
  }
  func finishCapture() { runtime?.finishCapture() }
  func setPaused(_ paused: Bool) { runtime?.setPaused(paused) }
  func stop() { runtime?.stop() }
}

@MainActor
final class BodyCaptureHostViewController: UIViewController {
  private let readyHandler: (BodyCaptureController) -> Void
  private let updateHandler: (BodyCaptureUpdate) -> Void
  private let finishedHandler: (BodyCaptureArchive) -> Void
  private let failureHandler: (Error) -> Void
  private var runtime: BodyCaptureRuntime?
  private(set) var controller: BodyCaptureController?
  private var spatialGuide = BodyCaptureSpatialGuide()
  private var guideExpiry: Task<Void, Never>?
  private var latestGuide: BodyCaptureGuideState?
  private var reduceMotion = false

  init(directory: URL, seed: BodyCaptureArchive?, missingAngles: [Double],
       onReady: @escaping (BodyCaptureController) -> Void,
       onUpdate: @escaping (BodyCaptureUpdate) -> Void,
       onFinished: @escaping (BodyCaptureArchive) -> Void,
       onFailure: @escaping (Error) -> Void) {
    readyHandler = onReady
    updateHandler = onUpdate
    finishedHandler = onFinished
    failureHandler = onFailure
    super.init(nibName: nil, bundle: nil)
    let runtime = BodyCaptureRuntime(directory: directory, seed: seed, missingAngles: missingAngles,
                                     onReady: { [weak self] in self?.notifyReady() },
                                     onUpdate: { [weak self] in self?.receive($0) },
                                     onFinished: { [weak self] in self?.finishedHandler($0) },
                                     onFailure: { [weak self] in self?.failureHandler($0) })
    self.runtime = runtime
    controller = BodyCaptureController(runtime: runtime)
  }

  required init?(coder: NSCoder) { return nil }

  override func loadView() {
    let cameraView = ARSCNView(frame: .zero)
    cameraView.scene = SCNScene()
    cameraView.automaticallyUpdatesLighting = false
    cameraView.session = runtime?.session ?? ARSession()
    cameraView.scene.rootNode.addChildNode(spatialGuide.root)
    cameraView.accessibilityElementsHidden = true
    view = cameraView
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    updateViewport()
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    updateViewport()
    runtime?.startSession()
  }

  private func updateViewport() {
    let portrait = view.window?.windowScene?.effectiveGeometry.interfaceOrientation == .portrait
    runtime?.setViewport(size: view.bounds.size, portrait: portrait)
  }

  private func notifyReady() {
    guard let controller else { return }
    readyHandler(controller)
  }

  func setReduceMotion(_ value: Bool) {
    guard reduceMotion != value else { return }
    reduceMotion = value
    spatialGuide.update(latestGuide, now: ProcessInfo.processInfo.systemUptime, reduceMotion: value)
  }

  private func receive(_ update: BodyCaptureUpdate) {
    if let guide = update.guide {
      latestGuide = guide
      guideExpiry?.cancel()
      let now = ProcessInfo.processInfo.systemUptime
      spatialGuide.update(guide, now: now, reduceMotion: reduceMotion)
      guideExpiry = Task { [weak self] in
        let delay = guide.observedAt + BodyCaptureGuideState.maximumAge - now
        do { try await Task.sleep(for: .seconds(max(0, delay))) }
        catch { return }
        guard !Task.isCancelled else { return }
        self?.latestGuide = nil
        self?.spatialGuide.update(nil, now: ProcessInfo.processInfo.systemUptime, reduceMotion: true)
      }
    }
    updateHandler(update)
  }

  deinit { guideExpiry?.cancel() }
}

enum BodyCaptureCameraError: LocalizedError, Equatable {
  case permission
  case unsupported

  var errorDescription: String? {
    switch self {
    case .permission: "Camera access is not authorized."
    case .unsupported: "This device does not support body capture with LiDAR."
    }
  }
}

// Capture state is serial-queue confined; viewport and callback gates use controlLock.
private final class BodyCaptureRuntime: NSObject, ARSessionDelegate, @unchecked Sendable {
  private struct Viewport: Equatable {
    var size = CGSize.zero
    var portrait = false
  }

  private struct CameraSample {
    let time: TimeInterval
    let position: SIMD3<Float>
    let rotation: simd_quatf

    init(time: TimeInterval, transform: simd_float4x4) {
      self.time = time
      position = transform.columns.3.xyz
      rotation = simd_quatf(transform)
    }

    func angle(from other: CameraSample) -> Double {
      let dot = Double(abs(simd_dot(rotation.vector, other.rotation.vector)))
      return 2 * acos(min(1, dot))
    }
  }

  private struct Rates {
    let speed: Double
    let angularSpeed: Double
    let aimSpeed: Double
    let scaleSpeed: Double
    var stationary: Bool { speed <= 0.45 && angularSpeed <= 0.55 }
  }

  private enum Rejection: String {
    case orientation, tracking, lateAnalysis, person, framing, depth, subjectMoved, blur, redundant, capacity
  }

#if DEBUG
  private static let logger = Logger(subsystem: "app.onyou", category: "ScannerCapture")
  private var rejections: [Rejection: Int] = [:]
  private var replacements = 0
  private var lastDiagnostic = -Double.infinity
#endif

  let session = ARSession()
  private let directory: URL
  private let queue = DispatchQueue(label: "app.onyou.body-capture", qos: .userInitiated)
  private let onReady: @MainActor () -> Void
  private let onUpdate: @MainActor (BodyCaptureUpdate) -> Void
  private let onFinished: @MainActor (BodyCaptureArchive) -> Void
  private let onFailure: @MainActor (Error) -> Void
  private let controlLock = NSLock()
  private var viewport = Viewport()
  private var callbacksEnabled = true
  private var promptVisible = false
  private var observedViewport = Viewport()
  private var sampler: DispatchSourceTimer?
  private var configuration: ARWorldTrackingConfiguration?
  private var readySent = false
  private var interrupted = false
  private var stopped = false
  private var finished = false
  private var captureComplete = false
  private var previousCamera: CameraSample?
  private var lastFrameTimestamp = -Double.infinity
  private var calibration = BodyCaptureCalibration()
  private var baseline: BodyCaptureBaseline?
  private var calibratedExtent: Double?
  private var candidateGuidePlacement: BodyCaptureGuideState.Placement?
  private var guidePlacement: BodyCaptureGuideState.Placement?
  private var cueState = BodyCaptureCue()
  private var turn: BodyCaptureTurn
  private var coverage: BodyCaptureCoverage
  private var samples: [BodyCaptureStoredSample]
  private var nextSampleID: Int
  private let firstNewSampleID: Int
  private let analyzer = BodyCaptureFrameAnalyzer()
  private let writer: BodyCapturePhotoWriter

  init(directory: URL, seed: BodyCaptureArchive?, missingAngles: [Double],
       onReady: @escaping @MainActor () -> Void,
       onUpdate: @escaping @MainActor (BodyCaptureUpdate) -> Void,
       onFinished: @escaping @MainActor (BodyCaptureArchive) -> Void,
       onFailure: @escaping @MainActor (Error) -> Void) {
    self.directory = directory
    self.onReady = onReady
    self.onUpdate = onUpdate
    self.onFinished = onFinished
    self.onFailure = onFailure
    turn = BodyCaptureTurn(direction: seed?.direction, recoveringAngles: missingAngles)
    coverage = seed?.coverage ?? BodyCaptureCoverage()
    samples = seed?.samples ?? []
    nextSampleID = seed?.nextSampleID ?? 0
    firstNewSampleID = nextSampleID
    writer = BodyCapturePhotoWriter(directory: directory)
    super.init()
    session.delegateQueue = queue
    session.delegate = self
  }

  func setViewport(size: CGSize, portrait: Bool) {
    controlLock.withLock { viewport = Viewport(size: size, portrait: portrait) }
  }

  private var currentViewport: Viewport { controlLock.withLock { viewport } }
  private var canObserve: Bool { controlLock.withLock { callbacksEnabled && !promptVisible } }

  func startSession() {
    queue.async { [weak self] in
      guard let self, !stopped, !finished, configuration == nil else { return }
      guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
        fail(BodyCaptureCameraError.permission)
        return
      }
      guard BodyCaptureController.supported else { fail(BodyCaptureCameraError.unsupported); return }
      var isDirectory: ObjCBool = false
      guard directory.isFileURL,
            FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory),
            isDirectory.boolValue else { fail(BodyCaptureArchiveError.missingDirectory); return }
      if nextSampleID > 0 {
        do {
          // A paused recovery may have written samples beyond the last sealed archive.
          for name in try FileManager.default.contentsOfDirectory(atPath: directory.path) {
            guard name.hasPrefix("body-"), let dot = name.firstIndex(of: "."),
                  let id = Int(name[name.index(name.startIndex, offsetBy: 5)..<dot]),
                  id >= 0, id < Int.max else { continue }
            nextSampleID = max(nextSampleID, id + 1)
          }
        } catch {
          fail(error)
          return
        }
      }
      let configuration = ARWorldTrackingConfiguration()
      configuration.frameSemantics = .sceneDepth
      if let format = ARWorldTrackingConfiguration.recommendedVideoFormatFor4KResolution {
        configuration.videoFormat = format
      }
      self.configuration = configuration
      session.run(configuration, options: [])
      // Sample currentFrame, not the delegate's backlog of retained camera buffers.
      let sampler = DispatchSource.makeTimerSource(queue: queue)
      sampler.setEventHandler { [weak self] in self?.sample() }
      sampler.schedule(deadline: .now())
      self.sampler = sampler
      sampler.activate()
    }
  }

  func startScanning() async -> Bool {
    await withCheckedContinuation { continuation in
      queue.async {
        let view = self.currentViewport
        guard !self.stopped, !self.finished, !self.interrupted, self.canObserve, self.baseline == nil,
              view.portrait, view == self.observedViewport,
              let frame = self.session.currentFrame, case .normal = frame.camera.trackingState,
              let reference = self.calibration.lockBaseline(now: ProcessInfo.processInfo.systemUptime) else {
          continuation.resume(returning: false)
          return
        }
        let cameraReference = CameraSample(time: frame.timestamp, transform: reference.cameraTransform)
        let current = CameraSample(time: frame.timestamp, transform: frame.camera.transform)
        guard simd_distance(current.position, cameraReference.position) <= 0.25,
              current.angle(from: cameraReference) <= 18 * .pi / 180,
              reference.azimuth(from: current.position) != nil else {
          self.calibration.reset()
          continuation.resume(returning: false)
          return
        }
        self.baseline = reference
        self.guidePlacement = self.candidateGuidePlacement
        self.cueState = BodyCaptureCue()
        continuation.resume(returning: true)
      }
    }
  }

  func setPaused(_ visible: Bool) {
    controlLock.withLock { promptVisible = visible }
    queue.async { [weak self] in
      guard let self, !stopped, !finished else { return }
      if baseline == nil { calibration.reset() }
      previousCamera = nil
      turn.resetObservation()
      cueState = BodyCaptureCue()
      if visible { publish(instruction: "Scan paused.") }
    }
  }

  func finishCapture() {
    queue.async { [weak self] in
      guard let self, captureComplete, !stopped, !finished else { return }
      finished = true
      stopSession()
      let archive = BodyCaptureArchive(samples: samples, coverage: coverage,
                                       direction: turn.direction ?? 1, nextSampleID: nextSampleID)
      dispatchCallback { [onFinished] in onFinished(archive) }
    }
  }

  func stop() {
    guard controlLock.withLock({
      guard callbacksEnabled else { return false }
      callbacksEnabled = false
      return true
    }) else { return }
    queue.sync {
      stopped = true
      stopSession()
    }
  }

  func session(_ session: ARSession, didFailWithError error: Error) { fail(error) }

  func sessionWasInterrupted(_ session: ARSession) {
    guard !stopped, !finished else { return }
    interrupted = true
    if baseline == nil { calibration.reset() }
    turn.resetObservation()
    previousCamera = nil
    publish(instruction: "Camera paused. Keep the person in place.")
  }

  func sessionShouldAttemptRelocalization(_ session: ARSession) -> Bool { baseline != nil }

  func sessionInterruptionEnded(_ session: ARSession) {
    guard !stopped, !finished else { return }
    interrupted = false
    // Keep the existing AR world. Resetting tracking would invalidate the locked
    // person position and make any subsequent angles incompatible with saved ones.
  }

  private func sample() {
    guard !stopped, !finished, !captureComplete else { return }
    let start = DispatchTime.now()
    defer { sampler?.schedule(deadline: max(start + .milliseconds(200), .now())) }
    guard canObserve, !interrupted, let frame = session.currentFrame else { return }
    autoreleasepool {
      do { try process(frame, now: ProcessInfo.processInfo.systemUptime) }
      catch { fail(error) }
    }
  }

  private func process(_ frame: ARFrame, now: TimeInterval) throws {
    let view = currentViewport
    guard view.size.width > 1, view.size.height > 1 else { return }
    if !readySent {
      readySent = true
      dispatchCallback { [onReady] in onReady() }
    }
    if view != observedViewport {
      observedViewport = view
      if baseline == nil { calibration.reset() }
      if baseline != nil { turn.resetObservation() }
      cueState = BodyCaptureCue()
    }
    guard view.portrait else {
      unavailable("Hold iPhone upright.", reason: .orientation, at: now)
      return
    }
    guard case .normal = frame.camera.trackingState, (0...0.6).contains(now - frame.timestamp) else {
      unavailable("Pause while the camera finds its position.", reason: .tracking, at: now)
      return
    }
    guard frame.timestamp > lastFrameTimestamp else { return }
    lastFrameTimestamp = frame.timestamp
    let camera = CameraSample(time: frame.timestamp, transform: frame.camera.transform)
    let rates = rates(for: camera)
    let assessment = try analyzer.analyze(frame, viewport: view.size, now: now)
    let currentTime = ProcessInfo.processInfo.systemUptime
    guard canObserve, currentViewport == view else { return }
    guard (0...0.9).contains(currentTime - frame.timestamp) else {
      unavailable("Hold the phone steady for a moment.", reason: .lateAnalysis, at: currentTime)
      return
    }

    let roll = cameraRoll(frame: frame, viewport: view.size)
    let extent = assessment.subjectExtent(focalLength: Double(frame.camera.intrinsics.columns.0.x))
    let framingIssue: (Rejection, String)?
    if assessment.issue == .multiplePeople {
      framingIssue = (.person, "Keep only one person in view.")
    } else if !assessment.isFramed || assessment.issue == .missingPerson {
      framingIssue = (.framing, "Fit the person from head to toe.")
    } else if assessment.meters == nil || assessment.issue == .depth {
      framingIssue = (.depth, "LiDAR can’t see the whole person. Keep them unobstructed and within reach.")
    } else if let extent, let calibratedExtent, !(0.68...1.35).contains(extent / calibratedExtent) {
      framingIssue = (.framing, "Keep their head and feet clear of obstacles.")
    } else if abs(roll) > BodyCaptureCalibrationObservation.maximumRoll {
      framingIssue = (.orientation, "Hold iPhone upright.")
    } else {
      framingIssue = nil
    }

    // LiDAR samples the visible torso surface. Estimate a point just inside it
    // so front and back observations agree on one fixed, gravity-aligned center.
    let torso = assessment.torsoUV.flatMap { uv in
      assessment.meters.flatMap { worldPoint(frame: frame, uv: uv, depth: $0 + 0.12) }
    }
    if let baseline {
      let yaw = baseline.azimuth(from: camera.position)
      let anchored = torso.map { target in
        let offset = target - baseline.targetWorld
        return abs(offset.y) <= 0.40 && simd_length_squared(SIMD2(offset.x, offset.z)) <= 0.50 * 0.50
      } ?? false
      let correction = framingIssue ?? (!anchored ? (.subjectMoved, "Keep the person in the original spot.") : nil)
      var feedback = turn.update(yaw: yaw, observedAt: frame.timestamp, now: currentTime,
                                 usable: correction == nil, coverage: coverage)
      var cue = correction?.1 ?? feedback.instruction
      if let correction {
        reject(correction.0)
      } else if let yaw = turn.admissibleYaw, let mask = assessment.mask {
        let fullBody = assessment.fullBody
        if let rates, let turnRate = turn.yawRate,
           let quality = quality(frame, assessment: assessment, turnRate: turnRate, rates: rates) {
          if let selection = coverage.selection(azimuth: yaw, fullBody: fullBody, quality: quality) {
            if selection == .append && samples.count >= BodyCaptureController.maximumPhotos {
              reject(.capacity)
            } else {
              try accept(frame, mask: mask, yaw: yaw, fullBody: fullBody, quality: quality, selection: selection)
              feedback = turn.feedback(coverage: coverage)
              cue = feedback.instruction
            }
          } else {
            reject(.redundant)
          }
        } else if coverage.canRecord(azimuth: yaw) {
          reject(.blur)
          cue = "Slow down and keep the phone aimed at them."
        } else {
          reject(.redundant)
        }
      } else if turn.admissibleYaw == nil {
        reject(.tracking)
      }
      captureComplete = feedback.captureComplete
      publish(instruction: captureComplete ? "Checking your scan…" : cue, at: currentTime, feedback: feedback,
              guideTime: anchored || torso == nil ? frame.timestamp : nil)
    } else {
      let startCue = framingIssue?.1 ?? (!assessment.frontFacing ? "Start in front of them, facing each other." :
        !assessment.fullBody ? "Keep their face and both feet visible." : nil)
      if startCue == nil, let rates, let meters = assessment.meters, let bounds = assessment.bounds, let target = torso {
        calibration.update(BodyCaptureCalibrationObservation(
          observedAt: currentTime, meters: meters, targetWorld: target, cameraTransform: frame.camera.transform,
          roll: roll, bounds: bounds, frontFacing: assessment.frontFacing, trackingNormal: true,
          stationary: rates.stationary, depthQuality: assessment.depthQuality,
          sourcePersonHeight: assessment.sourcePersonHeight, fullBody: assessment.fullBody,
          clipped: !assessment.isFramed), now: currentTime)
        if calibration.ready(now: currentTime) {
          calibratedExtent = extent
          candidateGuidePlacement = guidePlacement(frame: frame, bounds: bounds, meters: meters + 0.12,
                                                    up: SIMD3(0, 1, 0), viewport: view.size)
        }
      } else {
        calibration.update(nil, now: currentTime)
        candidateGuidePlacement = nil
        if let framingIssue { reject(framingIssue.0) }
      }
      let ready = calibration.ready(now: currentTime)
      publish(instruction: ready ? "Tap Start scan, then walk around them." :
                startCue ?? "Hold briefly while they stand still.", at: currentTime, immediate: ready)
    }
  }

  private func accept(_ frame: ARFrame, mask: CVPixelBuffer, yaw: Double, fullBody: Bool, quality: Double,
                      selection: BodyCaptureCoverage.Selection) throws {
    let sample = try writer.write(frame: frame, sampleID: nextSampleID, azimuth: yaw, fullBody: fullBody, mask: mask)
    guard coverage.record(sampleID: sample.sampleID, imageURL: sample.imageURL, azimuth: sample.azimuth,
                          fullBody: fullBody, quality: quality, selection: selection) else {
      throw AvatarScanError.insufficientCoverage
    }
    nextSampleID += 1
    switch selection {
    case .append:
      samples.append(sample)
    case .replace(let id):
      guard let index = samples.firstIndex(where: { $0.sampleID == id }) else { throw AvatarScanError.insufficientCoverage }
      let old = samples[index]
      samples[index] = sample
      // On a resumed scan the model may still need its prior sealed archive.
      if id >= firstNewSampleID {
        for url in [old.imageURL, old.depthURL, old.maskURL] { try? FileManager.default.removeItem(at: url) }
      }
#if DEBUG
      replacements += 1
#endif
    }
    turn.recorded(yaw, addedView: selection == .append)
  }

  private func rates(for camera: CameraSample) -> Rates? {
    defer { previousCamera = camera }
    guard let previousCamera else { return nil }
    let elapsed = camera.time - previousCamera.time
    guard (0.04...0.9).contains(elapsed) else { return nil }
    let speed = Double(simd_distance(camera.position, previousCamera.position)) / elapsed
    let angular = camera.angle(from: previousCamera) / elapsed
    guard speed.isFinite, angular.isFinite else { return nil }
    // Panning to follow the same point is expected during an orbit. Estimate
    // blur from movement of that point in camera space, not raw world rotation.
    var aimSpeed = angular
    var scaleSpeed = 0.0
    if let target = baseline?.targetWorld {
      let before = previousCamera.rotation.inverse.act(target - previousCamera.position)
      let after = camera.rotation.inverse.act(target - camera.position)
      guard before.z < -0.2, after.z < -0.2 else { return nil }
      let oldUV = SIMD2(before.x, before.y) / before.z
      let newUV = SIMD2(after.x, after.y) / after.z
      aimSpeed = Double(simd_distance(oldUV, newUV)) / elapsed
      scaleSpeed = abs(log(Double(after.z / before.z))) / elapsed
    }
    return Rates(speed: speed, angularSpeed: angular, aimSpeed: aimSpeed, scaleSpeed: scaleSpeed)
  }

  private func quality(_ frame: ARFrame, assessment: BodyCaptureFrameAssessment,
                       turnRate: Double, rates: Rates) -> Double? {
    let exposure = frame.camera.exposureDuration, intrinsics = frame.camera.intrinsics
    let resolution = frame.camera.imageResolution
    let focal = Double(max(intrinsics.columns.0.x, intrinsics.columns.1.y))
    let width = assessment.sourcePersonWidth, height = assessment.sourcePersonHeight
    let referenceScale = min(1, 1920 / Double(max(resolution.width, resolution.height)))
    let smear = exposure * referenceScale * max(rates.aimSpeed * focal,
                                                abs(turnRate) * width / 2, rates.scaleSpeed * height / 2)
    guard exposure.isFinite, exposure > 0, width > 0, height > 0, focal > 0,
          smear.isFinite, smear <= 3 else { return nil }
    return 0.55 * (1 - smear / 3) + 0.30 * assessment.depthQuality + 0.15 * min(1, height * referenceScale / 1200)
  }

  private func worldPoint(frame: ARFrame, uv: CGPoint, depth: Double) -> SIMD3<Float>? {
    let intrinsics = frame.camera.intrinsics, size = frame.camera.imageResolution
    let fx = intrinsics.columns.0.x, fy = intrinsics.columns.1.y, z = Float(depth)
    guard fx > 0, fy > 0 else { return nil }
    let x = (Float(uv.x * size.width) - intrinsics.columns.2.x) * z / fx
    let y = -(Float(uv.y * size.height) - intrinsics.columns.2.y) * z / fy
    let point = (frame.camera.transform * SIMD4<Float>(x, y, -z, 1)).xyz
    return simd_length_squared(point).isFinite ? point : nil
  }

  private func cameraRoll(frame: ARFrame, viewport: CGSize) -> Double {
    let transform = frame.camera.transform
    let origin = transform.columns.3.xyz - transform.columns.2.xyz * 2
    let first = frame.camera.projectPoint(origin, orientation: .portrait, viewportSize: viewport)
    let second = frame.camera.projectPoint(origin + SIMD3<Float>(0, 1, 0), orientation: .portrait, viewportSize: viewport)
    let dx = Double(second.x - first.x), dy = Double(second.y - first.y)
    return hypot(dx, dy) > 0.01 ? atan2(dx, -dy) : .pi / 2
  }

  private func unavailable(_ instruction: String, reason: Rejection, at now: TimeInterval) {
    reject(reason)
    previousCamera = nil
    if baseline == nil { calibration.update(nil, now: now) }
    else { turn.resetObservation() }
    publish(instruction: instruction, at: now)
  }

  private func publish(instruction: String, at time: TimeInterval? = nil, feedback: BodyCaptureTurnFeedback? = nil,
                       guideTime: TimeInterval? = nil, immediate: Bool = false) {
    let feedback = feedback ?? turn.feedback(coverage: coverage)
    let now = time ?? ProcessInfo.processInfo.systemUptime
    let ready = baseline == nil && calibration.ready(now: now)
    let guide = guideTime.flatMap { observedAt in
      guidePlacement.map {
        BodyCaptureGuideState(placement: $0, capturedBins: BodyCaptureGuideState.capturedBins(in: coverage),
                              yaw: turn.currentAzimuth, neededAngle: feedback.missingAngles.first, observedAt: observedAt)
      }
    }
    let instruction = cueState.update(instruction, now: now,
                                      immediate: immediate || time == nil || captureComplete)
    let update = BodyCaptureUpdate(calibrationProgress: calibration.progress, calibrated: ready,
                                   observedAt: time, completedViews: feedback.completedViews,
                                   missingAngles: feedback.missingAngles, direction: turn.direction ?? 1,
                                   captureComplete: captureComplete, evidenceProgress: feedback.evidenceProgress,
                                   instruction: instruction, guide: guide)
    diagnose(now: now, needed: feedback.missingAngles.count)
    dispatchCallback { [onUpdate] in onUpdate(update) }
  }

  private func reject(_ reason: Rejection) {
#if DEBUG
    rejections[reason, default: 0] += 1
#endif
  }

  private func diagnose(now: TimeInterval, needed: Int) {
#if DEBUG
    guard baseline != nil, captureComplete || now - lastDiagnostic >= 5 else { return }
    lastDiagnostic = now
    let evidence = coverage.evidence
    let reasons = rejections.sorted { $0.key.rawValue < $1.key.rawValue }
      .map { "\($0.key.rawValue):\($0.value)" }.joined(separator: ",")
    Self.logger.debug("accepted=\(evidence.photos) replaced=\(self.replacements) bins=\(evidence.bins)/\(BodyCaptureCoverage.minimumBins) gapDegrees=\(Int((evidence.maximumGap * 180 / .pi).rounded())) fullBody=\(evidence.fullBodyPhotos)/\(BodyCaptureCoverage.minimumFullBodyPhotos) photosRemaining=\(max(0, BodyCaptureCoverage.minimumPhotos - evidence.photos)) targets=\(needed) complete=\(self.captureComplete) rejected=\(reasons, privacy: .public)")
    rejections.removeAll(keepingCapacity: true)
#endif
  }

  private func guidePlacement(frame: ARFrame, bounds: CGRect, meters: Double,
                              up: SIMD3<Float>, viewport: CGSize) -> BodyCaptureGuideState.Placement? {
    let display = frame.displayTransform(for: .portrait, viewportSize: viewport)
    let determinant = display.a * display.d - display.b * display.c
    guard determinant.isFinite, abs(determinant) > 1e-6 else { return nil }
    let inverse = display.inverted()
    func world(_ x: CGFloat, _ y: CGFloat) -> SIMD3<Float>? {
      worldPoint(frame: frame, uv: CGPoint(x: x, y: y).applying(inverse), depth: meters)
    }
    guard let center = world(bounds.midX, bounds.midY),
          let top = world(bounds.midX, bounds.minY), let bottom = world(bounds.midX, bounds.maxY),
          let left = world(bounds.minX, bounds.midY), let rightEdge = world(bounds.maxX, bounds.midY) else { return nil }
    let towardCamera = frame.camera.transform.columns.3.xyz - center
    let horizontal = simd_cross(up, towardCamera)
    guard simd_length_squared(horizontal) > 1e-6 else { return nil }
    let right = simd_normalize(horizontal)
    let normal = simd_normalize(simd_cross(right, up))
    let height = abs(simd_dot(top - bottom, up)) * 0.5 + 0.06
    let width = max(abs(simd_dot(rightEdge - left, right)) * 0.5 + 0.07, height * 0.46)
    guard height.isFinite, width.isFinite, height > 0.1, width > 0.1 else { return nil }
    let transform = simd_float4x4(columns: (SIMD4(right, 0), SIMD4(up, 0), SIMD4(normal, 0), SIMD4(center, 1)))
    return BodyCaptureGuideState.Placement(transform: transform, halfSize: SIMD2(width, height))
  }

  private func stopSession() {
    sampler?.cancel()
    sampler = nil
    session.delegate = nil
    session.pause()
  }

  private func fail(_ error: Error) {
    guard !stopped, !finished else { return }
    finished = true
    stopSession()
    dispatchCallback { [onFailure] in onFailure(error) }
  }

  private func dispatchCallback(_ callback: @escaping @MainActor () -> Void) {
    DispatchQueue.main.async { [weak self] in
      guard let self, self.controlLock.withLock({ self.callbacksEnabled }) else { return }
      callback()
    }
  }
}


private extension simd_float4 {
  var xyz: SIMD3<Float> { SIMD3<Float>(x, y, z) }
}
