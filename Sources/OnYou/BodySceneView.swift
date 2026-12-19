import SceneKit
import SwiftUI

struct BodySceneCameraRequest: Equatable {
  enum Action: Equatable { case turn(Float), front, back, reset }
  let id = UUID()
  var action: Action
}

struct BodySceneView: UIViewRepresentable {
  var measurements: BodyMeasurements
  var scan: ScannedBodySource? = nil
  var wireframe: Bool = false
  var tryOn: TryOnResult? = nil
  var showingGarment = true
  var cameraRequest: BodySceneCameraRequest? = nil
  var isActive = true
  var reduceMotion = false
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeUIView(context: Context) -> SCNView {
    let view = Viewport()
    view.scene = context.coordinator.scene
    view.backgroundColor = UIColor { traits in
      traits.userInterfaceStyle == .dark ? UIColor(white: 0.12, alpha: 1) : UIColor(white: 0.965, alpha: 1)
    }
    view.antialiasingMode = .multisampling4X
    view.rendersContinuously = false
    view.allowsCameraControl = true
    view.defaultCameraController.interactionMode = .orbitTurntable
    view.defaultCameraController.automaticTarget = false
    view.defaultCameraController.inertiaEnabled = !(reduceMotion || systemReduceMotion)
    view.defaultCameraController.minimumHorizontalAngle = -360
    view.defaultCameraController.maximumHorizontalAngle = 360
    view.defaultCameraController.target = SCNVector3(0, 0.9, 0)
    view.defaultCameraController.minimumVerticalAngle = -25
    view.defaultCameraController.maximumVerticalAngle = 30
    view.cameraControlConfiguration.allowsTranslation = false
    view.cameraControlConfiguration.autoSwitchToFreeCamera = false
    view.pointOfView = context.coordinator.camera
    context.coordinator.renderView = view
    view.resized = { [weak coordinator = context.coordinator] size in coordinator?.resize(size) }
    view.accessibilityCustomActions = context.coordinator.makeAccessibilityActions(for: view)
    context.coordinator.observeCameraGestures(in: view)
    view.isAccessibilityElement = true
    view.accessibilityLabel = "Body model"
    view.accessibilityHint = "Drag to rotate. Pinch to zoom."
    view.accessibilityIdentifier = "body.scene"
    return view
  }

  static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
    view.isPlaying = false
    coordinator.stopObservingCameraGestures(in: view)
    view.accessibilityCustomActions = nil
    view.scene = nil
    view.pointOfView = nil
    view.delegate = nil
    coordinator.detach()
  }

  func updateUIView(_ view: SCNView, context: Context) {
    let c = context.coordinator
    let active = isActive && scenePhase == .active
    let reduced = reduceMotion || systemReduceMotion
    c.isActive = active
    if let scan {
      if c.loadedScan != scan || c.scannedNode == nil {
        c.updateScan(scan)
        view.pointOfView = c.camera
      }
    } else if c.measurements != measurements || c.loadedScan != nil {
      c.update(measurements)
      view.pointOfView = c.camera
    }
    c.updateTryOn(tryOn, showing: showingGarment, reduceMotion: reduced)
    c.scene.isPaused = !active
    view.isPlaying = active && (c.isSettling || c.isCameraTransitioning)
    if let request = cameraRequest, request.id != c.lastCameraRequest {
      c.lastCameraRequest = request.id
      switch request.action {
      case .turn(let delta): c.turn(view, by: delta)
      case .front: c.inspect(view, angle: 0, height: c.currentHeight)
      case .back: c.inspect(view, angle: .pi, height: c.currentHeight)
      case .reset: c.resetCamera(view, height: c.currentHeight)
      }
    }
    view.defaultCameraController.inertiaEnabled = !reduced
    c.body.geometry?.firstMaterial?.fillMode = wireframe ? .lines : .fill
    c.wireframe = wireframe
    c.updateAccessibility()
  }

  private final class Viewport: SCNView {
    var resized: ((CGSize) -> Void)?
    private var previousSize = CGSize.zero

    override func didMoveToWindow() {
      super.didMoveToWindow()
      if let scale = window?.windowScene?.screen.nativeScale { contentScaleFactor = scale }
    }

    override func layoutSubviews() {
      super.layoutSubviews()
      guard bounds.size != previousSize else { return }
      previousSize = bounds.size
      resized?(bounds.size)
    }
  }

  @MainActor final class Coordinator: NSObject {
    var scene = SCNScene()
    var body = SCNNode()
    var wireframe = false
    var camera = SCNNode()
    var loadedScan: ScannedBodySource?
    var scannedNode: SCNNode?
    var measurements: BodyMeasurements?
    var angle: Float = 0
    var loadedTryOnID: UUID?
    var garmentVisible = true
    var garmentNode: SCNNode?
    var failure: String?
    var lastCameraRequest: UUID?
    private(set) var isSettling = false
    private(set) var isCameraTransitioning = false
    var isActive = true
    var currentHeight: Float = 1.75
    var reduceMotion = false
    weak var renderView: SCNView?
    private var settlementFinished = false
    private var settlementGeneration = UUID()
    private var cameraTransitionGeneration = UUID()

    func makeAccessibilityActions(for view: SCNView) -> [UIAccessibilityCustomAction] {
      [
        UIAccessibilityCustomAction(name: "Rotate left") { [weak self, weak view] _ in
          guard let self, let view else { return false }
          self.turn(view, by: -.pi / 6)
          return true
        },
        UIAccessibilityCustomAction(name: "Rotate right") { [weak self, weak view] _ in
          guard let self, let view else { return false }
          self.turn(view, by: .pi / 6)
          return true
        },
        UIAccessibilityCustomAction(name: "Zoom in") { [weak self, weak view] _ in
          guard let self, let view else { return false }
          self.zoom(view, factor: 0.8)
          return true
        },
        UIAccessibilityCustomAction(name: "Zoom out") { [weak self, weak view] _ in
          guard let self, let view else { return false }
          self.zoom(view, factor: 1.25)
          return true
        },
        UIAccessibilityCustomAction(name: "Reset view") { [weak self, weak view] _ in
          guard let self, let view else { return false }
          self.resetCamera(view, height: self.currentHeight)
          return true
        }
      ]
    }
    func observeCameraGestures(in view: SCNView) {
      for gesture in view.gestureRecognizers ?? [] where
        gesture is UIPanGestureRecognizer || gesture is UIPinchGestureRecognizer || gesture is UIRotationGestureRecognizer {
        gesture.addTarget(self, action: #selector(cameraGestureChanged(_:)))
      }
    }

    func stopObservingCameraGestures(in view: SCNView) {
      for gesture in view.gestureRecognizers ?? [] {
        gesture.removeTarget(self, action: #selector(cameraGestureChanged(_:)))
      }
    }

    @objc private func cameraGestureChanged(_ gesture: UIGestureRecognizer) {
      guard gesture.state == .began || gesture.state == .changed else { return }
      interruptCameraTransition()
    }

    func interruptCameraTransition() {
      guard isCameraTransitioning else { return }
      let position = camera.presentation.position
      let orientation = camera.presentation.orientation
      camera.removeAllAnimations()
      camera.position = position
      camera.orientation = orientation
      angle = atan2(position.x, position.z - 0.035)
      cameraTransitionGeneration = UUID()
      isCameraTransitioning = false
      renderView?.isPlaying = isActive && isSettling
    }
    private var referenceTask: Task<Void, Never>?
    private var referenceElements: [SCNGeometryElement]?
    private var viewportAspect: Float = 1
    private var orbitRadius: Float = 0
    private static let fieldOfView: Float = 33

    override init() {
      super.init()
      scene.rootNode.addChildNode(body)
      body.name = "avatar.reference"
      camera.camera = SCNCamera()
      camera.camera?.projectionDirection = .vertical
      camera.camera?.fieldOfView = CGFloat(Self.fieldOfView)
      camera.camera?.zNear = 0.05
      camera.camera?.zFar = 30
      camera.camera?.wantsHDR = false
      camera.camera?.wantsExposureAdaptation = false
      scene.rootNode.addChildNode(camera)
      positionCamera(angle: 0, height: currentHeight)
      addLight(.ambient, intensity: 420)
      addLight(.directional, intensity: 980, angles: SCNVector3(-0.58, -0.56, 0))
      addLight(.directional, intensity: 380, angles: SCNVector3(-0.24, 0.82, 0))
      addLight(.directional, intensity: 480, angles: SCNVector3(-0.35, 2.48, 0))
      // Soft contact cue without a per-frame shadow map or relighting scan textures.
      let shadow = SCNPlane(width: 0.85, height: 0.55)
      shadow.firstMaterial?.lightingModel = .constant
      shadow.firstMaterial?.diffuse.contents = Self.contactShadow
      shadow.firstMaterial?.writesToDepthBuffer = false
      let shadowNode = SCNNode(geometry: shadow)
      shadowNode.eulerAngles.x = -.pi / 2
      shadowNode.position.y = -0.005
      scene.rootNode.addChildNode(shadowNode)
    }

    private static let contactShadow: UIImage = {
      let size = CGSize(width: 128, height: 128)
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      return UIGraphicsImageRenderer(size: size, format: format).image { context in
        let colors = [
          UIColor.black.withAlphaComponent(0.20).cgColor,
          UIColor.black.withAlphaComponent(0.085).cgColor,
          UIColor.black.withAlphaComponent(0).cgColor
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.44, 1]) {
          let center = CGPoint(x: 64, y: 64)
          context.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                               endCenter: center, endRadius: 64, options: [])
        }
      }
    }()

    private func addLight(_ type: SCNLight.LightType, intensity: CGFloat, angles: SCNVector3 = SCNVector3Zero) {
      let light = SCNLight()
      light.type = type
      light.intensity = intensity
      let node = SCNNode()
      node.light = light
      node.eulerAngles = angles
      scene.rootNode.addChildNode(node)
    }

    func update(_ values: BodyMeasurements) {
      referenceTask?.cancel()
      let reset = body.isHidden || body.geometry == nil || loadedScan != nil
      scannedNode?.removeFromParentNode()
      scannedNode = nil
      loadedScan = nil
      measurements = values
      failure = nil
      referenceTask = Task { [weak self] in
        do {
          let avatar = try await ReferenceAvatarGenerator.shared.generate(values)
          try Task.checkCancellation()
          guard let self else { return }
          body.geometry = geometry(avatar)
          body.position = SCNVector3Zero
          body.isHidden = false
          let bounds = avatar.mesh
          let x = max(abs(bounds.minimum.x), abs(bounds.maximum.x))
          let z = max(abs(bounds.minimum.z - 0.035), abs(bounds.maximum.z - 0.035))
          frameBody(height: Float(values.height / 100), radius: simd_length(SIMD2(x, z)), reset: reset)
          updateAccessibility()
          // Publish a frame even when there is no gesture or animation driving the view.
          renderView?.setNeedsDisplay()
        } catch {
          guard !Task.isCancelled, let self else { return }
          failure = "The body model couldn’t be opened. Close and reopen this screen to try again."
          body.isHidden = false
          if body.geometry == nil {
            let label = SCNText(string: "Model unavailable", extrusionDepth: 0)
            label.font = .systemFont(ofSize: 0.075)
            label.firstMaterial?.diffuse.contents = UIColor.secondaryLabel
            body.geometry = label
            body.position = SCNVector3(-0.34, 0.9, 0)
            positionCamera(angle: 0, height: currentHeight)
          }
          renderView?.setNeedsDisplay()
          updateAccessibility()
        }
      }
    }

    func updateAccessibility() {
      guard let view = renderView else { return }
      let value: String
      if let failure {
        value = failure
      } else if loadedScan != nil {
        value = "Textured body scan. Drag to rotate. Pinch to zoom."
      } else if body.geometry != nil, let measurements {
        value = "Height \(measurements.height.formatted()) centimeters, chest \(measurements.chest.formatted()), waist \(measurements.waist.formatted()), hips \(measurements.hips.formatted())"
      } else {
        value = "Opening the body model"
      }
      if view.accessibilityValue != value { view.accessibilityValue = value }
    }

    func updateScan(_ source: ScannedBodySource) {
      referenceTask?.cancel()
      measurements = nil
      scannedNode?.removeFromParentNode()
      // Apply canonical yaw AFTER the saved scene's normalization transform.
      // Rotating the normalized root itself would rotate before its translation.
      let owner = SCNNode()
      owner.name = "avatar.normalized-owner"
      owner.addChildNode(source.scene.makeNode())
      scannedNode = owner
      scene.rootNode.addChildNode(owner)
      loadedScan = source
      body.isHidden = true
      failure = nil
      let calibration = source.scene.calibration
      let halfWidth = calibration.size.x * calibration.scale * 0.5
      let halfDepth = calibration.size.z * calibration.scale * 0.5 + 0.035
      frameBody(height: Float(source.referenceHeightCM / 100), radius: simd_length(SIMD2(halfWidth, halfDepth)), reset: true)
    }

    func detach() {
      referenceTask?.cancel()
      referenceTask = nil
      settlementGeneration = UUID()
      cameraTransitionGeneration = UUID()
      garmentNode?.removeAction(forKey: "tryon.settle")
      garmentNode?.removeFromParentNode(); garmentNode = nil
      isSettling = false; isCameraTransitioning = false; settlementFinished = false; renderView = nil
      scannedNode?.removeFromParentNode(); scannedNode = nil
      loadedScan = nil; loadedTryOnID = nil
      scene.rootNode.childNodes.forEach { $0.removeFromParentNode() }
    }

    func updateTryOn(_ result: TryOnResult?, showing: Bool, reduceMotion: Bool = false) {
      self.reduceMotion = reduceMotion
      if reduceMotion && isCameraTransitioning {
        cameraTransitionGeneration = UUID()
        camera.removeAllAnimations()
        isCameraTransitioning = false
      }
      if loadedTryOnID != result?.id {
        settlementGeneration = UUID()
        garmentNode?.removeAction(forKey: "tryon.settle")
        garmentNode?.removeFromParentNode()
        garmentNode = result?.garment.makeNode()
        loadedTryOnID = result?.id
        isSettling = false; settlementFinished = false
        if let garmentNode { scene.rootNode.addChildNode(garmentNode) }
      }
      garmentVisible = showing
      scannedNode?.eulerAngles.y = result?.bodyYaw ?? 0
      garmentNode?.isHidden = !showing
      guard let node = garmentNode else { return }
      if reduceMotion {
        node.removeAction(forKey: "tryon.settle")
        node.position = SCNVector3(0, 0, 0)
        isSettling = false; settlementFinished = true
        return
      }
      if !showing {
        if isSettling {
          settlementGeneration = UUID()
          node.removeAction(forKey: "tryon.settle")
          node.position = SCNVector3(0, 0, 0)
          isSettling = false; settlementFinished = true
        }
        return
      }
      guard !settlementFinished, !isSettling else { return }
      let fall = SCNAction.move(to: SCNVector3(0, 0.004, 0), duration: 0.56)
      fall.timingMode = .easeInEaseOut
      let settle = SCNAction.move(to: SCNVector3(0, 0, 0), duration: 0.24)
      settle.timingMode = .easeOut
      let token = UUID()
      settlementGeneration = token
      node.position = SCNVector3(0, 0.075, 0)
      isSettling = true
      node.runAction(.sequence([fall, settle]), forKey: "tryon.settle") { [weak self] in
        Task { @MainActor [weak self] in
          guard let self, self.settlementGeneration == token else { return }
          self.isSettling = false
          self.settlementFinished = true
          self.renderView?.isPlaying = self.isActive && self.isCameraTransitioning
        }
      }
    }

    private func target(height: Float) -> SIMD3<Float> { SIMD3(0, height * 0.51, 0.035) }

    private func framingDistance(height: Float) -> Float {
      let tanHalfVertical = tan(Self.fieldOfView * .pi / 360)
      let tanHalfHorizontal = tanHalfVertical * viewportAspect
      // The horizontal field of view narrows in tall windows. A circular XZ
      // bound preserves full-body framing through an entire turn.
      let horizontalFit = 1.06 * orbitRadius * hypot(1, 1 / tanHalfHorizontal)
      return max(max(2.8, height * 1.9), horizontalFit)
    }

    func resize(_ size: CGSize) {
      guard size.width > 0, size.height > 0 else { return }
      let previousDistance = framingDistance(height: currentHeight)
      let newAspect = Float(size.width / size.height)
      guard newAspect != viewportAspect else { return }
      viewportAspect = newAspect
      let newDistance = framingDistance(height: currentHeight)
      guard previousDistance != newDistance, loadedScan != nil || body.geometry != nil else { return }
      interruptCameraTransition()
      let pivot = target(height: currentHeight)
      let offset = camera.simdPosition - pivot
      camera.simdPosition = pivot + offset * (newDistance / previousDistance)
      renderView?.setNeedsDisplay()
    }

    private func frameBody(height: Float, radius: Float, reset: Bool) {
      interruptCameraTransition()
      let oldTarget = target(height: currentHeight)
      let distance = framingDistance(height: currentHeight)
      let offset = (renderView?.pointOfView ?? camera).simdPosition - oldTarget
      currentHeight = height
      orbitRadius = radius
      let pivot = target(height: height)
      renderView?.defaultCameraController.target = SCNVector3(pivot)
      if reset {
        positionCamera(angle: 0, height: height)
      } else {
        camera.simdPosition = pivot + offset * (framingDistance(height: height) / distance)
        camera.look(at: SCNVector3(pivot))
      }
      renderView?.pointOfView = camera
    }

    func positionCamera(angle: Float, height: Float) {
      self.angle = angle
      let distance = framingDistance(height: height)
      let pivot = target(height: height)
      camera.simdPosition = SIMD3(sin(angle) * distance, height * 0.54, cos(angle) * distance + pivot.z)
      camera.look(at: SCNVector3(pivot))
    }

    func inspect(_ view: SCNView, angle: Float, height: Float) {
      let target = self.target(height: height)
      let current = cameraPosition(in: view)
      let offset = current - target
      let distance = max(0.2, simd_length(offset))
      let pitch = atan2(offset.y, simd_length(SIMD2(offset.x, offset.z)))
      let horizontal = distance * cos(pitch)
      moveCamera(view, angle: angle, height: height, distance: horizontal, y: target.y + distance * sin(pitch))
    }

    func resetCamera(_ view: SCNView, height: Float) {
      let distance = framingDistance(height: height)
      moveCamera(view, angle: 0, height: height, distance: distance, y: height * 0.54)
    }

    func zoom(_ view: SCNView, factor: Float) {
      interruptCameraTransition()
      let target = self.target(height: currentHeight)
      let offset = (view.pointOfView?.simdWorldPosition ?? camera.simdWorldPosition) - target
      let oldDistance = simd_length(offset)
      guard factor.isFinite, factor > 0, oldDistance.isFinite, oldDistance > 0.01 else { return }
      let distance = min(max(currentHeight * 3.5, framingDistance(height: currentHeight)),
                         max(currentHeight * 0.65, oldDistance * factor))
      let scaled = offset * (distance / oldDistance)
      moveCamera(view, angle: atan2(scaled.x, scaled.z), height: currentHeight,
                 distance: simd_length(SIMD2(scaled.x, scaled.z)), y: target.y + scaled.y)
    }

    private func moveCamera(_ view: SCNView, angle: Float, height: Float, distance: Float, y: Float) {
      self.angle = angle
      let target = SCNVector3(target(height: height))
      let position = SCNVector3(sin(angle) * distance, y, cos(angle) * distance + target.z)
      guard !reduceMotion else {
        camera.removeAllAnimations()
        cameraTransitionGeneration = UUID()
        isCameraTransitioning = false
        camera.position = position
        camera.look(at: target)
        view.pointOfView = camera
        view.isPlaying = isActive && isSettling
        return
      }
      let current = view.pointOfView ?? camera
      let source = isCameraTransitioning ? current.presentation : current
      let currentPosition = source.position
      let currentOrientation = source.orientation
      camera.removeAllAnimations()
      camera.position = currentPosition
      camera.orientation = currentOrientation
      let token = UUID()
      cameraTransitionGeneration = token
      isCameraTransitioning = true
      view.isPlaying = isActive
      SCNTransaction.begin()
      SCNTransaction.animationDuration = 0.32
      SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      SCNTransaction.completionBlock = { [weak self] in
        Task { @MainActor [weak self] in
          guard let self, self.cameraTransitionGeneration == token else { return }
          self.isCameraTransitioning = false
          self.renderView?.isPlaying = self.isActive && self.isSettling && self.renderView?.scene?.isPaused == false
        }
      }
      camera.position = position
      camera.look(at: target)
      SCNTransaction.commit()
      view.pointOfView = camera
    }

    func turn(_ view: SCNView, by delta: Float) {
      let height = currentHeight
      let target = SIMD3<Float>(0, height * 0.51, 0.035)
      let current = cameraPosition(in: view)
      let offset = current - target
      let distance = max(0.2, simd_length(offset))
      let pitch = atan2(offset.y, simd_length(SIMD2(offset.x, offset.z)))
      let horizontal = distance * cos(pitch)
      let angle = atan2(offset.x, offset.z) + delta
      moveCamera(view, angle: angle, height: height, distance: horizontal, y: target.y + distance * sin(pitch))
    }

    private func cameraPosition(in view: SCNView) -> SIMD3<Float> {
      let node = view.pointOfView ?? camera
      return isCameraTransitioning ? node.presentation.simdWorldPosition : node.simdWorldPosition
    }

    private func geometry(_ avatar: ReferenceAvatarGeometry) -> SCNGeometry {
      let mesh = avatar.mesh
      let vertexData = mesh.vertices.withUnsafeBytes { Data($0) }
      func source(_ semantic: SCNGeometrySource.Semantic, offset: Int) -> SCNGeometrySource {
        SCNGeometrySource(data: vertexData, semantic: semantic, vectorCount: mesh.vertices.count,
          usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: MemoryLayout<Float>.stride,
          dataOffset: offset, dataStride: MemoryLayout<RendererVertex>.stride)
      }
      if referenceElements == nil {
        referenceElements = mesh.indices.withUnsafeBytes { bytes in
          let stride = MemoryLayout<UInt16>.stride
          func element(start: Int, count: Int) -> SCNGeometryElement {
            let data = Data(bytes: bytes.baseAddress! + start * stride, count: count * stride)
            return SCNGeometryElement(data: data, primitiveType: .triangles, primitiveCount: count / 3, bytesPerIndex: stride)
          }
          return [
            element(start: 0, count: avatar.skinIndexCount),
            element(start: avatar.skinIndexCount, count: mesh.indices.count - avatar.skinIndexCount)
          ]
        }
      }
      let geometry = SCNGeometry(sources: [
        source(.vertex, offset: MemoryLayout<RendererVertex>.offset(of: \.position)!),
        source(.normal, offset: MemoryLayout<RendererVertex>.offset(of: \.normal)!)
      ], elements: referenceElements)
      let skin = SCNMaterial()
      skin.lightingModel = .physicallyBased
      skin.diffuse.contents = UIColor(red: 0.69, green: 0.665, blue: 0.63, alpha: 1)
      skin.roughness.contents = 0.72
      skin.fillMode = wireframe ? .lines : .fill
      let shorts = SCNMaterial()
      shorts.lightingModel = .physicallyBased
      shorts.diffuse.contents = UIColor(red: 0.20, green: 0.23, blue: 0.27, alpha: 1)
      shorts.roughness.contents = 0.92
      geometry.materials = [skin, shorts]
      return geometry
    }
  }
}

struct ScannedBodySource: Equatable {
  var url: URL
  var scene: PreparedAvatarScene
  var referenceHeightCM: Double { scene.calibration.referenceHeightCM }
  static func == (a: Self,b: Self) -> Bool { a.url == b.url && a.scene === b.scene }
}
