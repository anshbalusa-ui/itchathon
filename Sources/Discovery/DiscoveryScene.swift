import Observation
import SceneKit
import SwiftUI
import UIKit

/// A feed owns one reference scene and one garment, not one scene per card.
@MainActor
@Observable
final class DiscoveryScene {
    private(set) var scene: SCNScene?
    private(set) var issue: String?
    private(set) var incompatible = false
    private(set) var assetID: UUID?
    private(set) var yaw: Float = 0
    private(set) var distance: Float = 3.6
    static let referenceID = UUID(uuidString: "2c2b9358-8c8c-5146-829e-6d9415e86969")!

    func present(_ garment: PublishedGarment?) {
        guard let garment else {
            clearGarment()
            incompatible = false
            issue = "This publication is unavailable. Import its latest approved listing to view it again."
            return
        }
        // The package decoder pins both v1 and v2 to their declared authored
        // reference. Neither this check nor an accepted scan establishes personal placement.
        guard garment.referenceModelID == Self.referenceID,
              case .authoredReference = garment.previewTarget.admit(.tee) else {
            clearGarment()
            incompatible = true
            issue = "This garment requires a different reference. Discover keeps Fit Model A and meter scale unchanged; this item cannot be placed on it."
            return
        }
        if scene == nil {
            scene = PublishedGarmentScene.make(for: garment)
            scene?.background.contents = UIColor.secondarySystemGroupedBackground
            if let camera = cameraNode?.camera {
                camera.fieldOfView = 33
                camera.projectionDirection = .vertical
            }
            updateCamera()
        } else if assetID != garment.publicationID {
            let next = PublishedGarmentScene.makeGarmentNode(for: garment, placement: garment.placement)
            scene?.rootNode.childNode(withName: "published-garment", recursively: false)?.removeFromParentNode()
            scene?.rootNode.addChildNode(next)
        }
        assetID = garment.publicationID
        incompatible = false
        issue = nil
    }

    var cameraNode: SCNNode? {
        scene?.rootNode.childNode(withName: "published-garment-camera", recursively: false)
    }

    func clearGarment() {
        scene?.rootNode.childNode(withName: "published-garment", recursively: false)?.removeFromParentNode()
        assetID = nil
    }

    func orbit(to value: Float) {
        yaw = value
        updateCamera()
    }

    func zoom(to value: Float) {
        distance = min(6, max(1.4, value))
        updateCamera()
    }

    func reset() {
        yaw = 0
        distance = 3.6
        updateCamera()
    }

    private func updateCamera() {
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        cameraNode?.position = SCNVector3(sin(yaw) * distance, 0.9, cos(yaw) * distance)
        cameraNode?.eulerAngles = SCNVector3(0, yaw, 0)
        SCNTransaction.commit()
    }
}

struct DiscoveryViewport: UIViewRepresentable {
    let model: DiscoveryScene
    let onStep: ((Int) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(model: model, onStep: onStep) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .secondarySystemGroupedBackground
        view.autoenablesDefaultLighting = true
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = false
        view.isPlaying = false
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "discover.scene"
        view.accessibilityLabel = "Nonpersonal Fit Model A wearing the published garment"
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.delegate = context.coordinator
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch(_:)))
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(pinch)
        context.coordinator.view = view
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.onStep = onStep
        view.accessibilityHint = onStep == nil
            ? "Drag horizontally to rotate or pinch to zoom. Use Previous and Next to change products."
            : "Swipe vertically for products. Drag horizontally to rotate, or pinch to zoom. Angle and navigation buttons are also available."
        if view.scene !== model.scene { view.scene = model.scene }
        view.pointOfView = model.cameraNode
        view.accessibilityValue = "Angle \(Int((model.yaw * 180 / .pi).rounded())) degrees, distance \(String(format: "%.2f", model.distance)) meters"
        view.setNeedsDisplay()
    }

    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        view.scene = nil
        coordinator.view = nil
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let model: DiscoveryScene
        var onStep: ((Int) -> Void)?
        weak var view: SCNView?
        private var startingYaw: Float = 0
        private var startingDistance: Float = 0
        private var vertical: Bool?

        init(model: DiscoveryScene, onStep: ((Int) -> Void)?) {
            self.model = model
            self.onStep = onStep
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard onStep == nil, let pan = gesture as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        @objc func pan(_ gesture: UIPanGestureRecognizer) {
            let delta = gesture.translation(in: gesture.view)
            if gesture.state == .began {
                startingYaw = model.yaw
                vertical = nil
            }
            if vertical == nil && max(abs(delta.x), abs(delta.y)) > 12 {
                vertical = abs(delta.y) > abs(delta.x) * 1.25
            }
            if vertical == false {
                model.orbit(to: startingYaw - Float(delta.x) * 0.012)
                view?.setNeedsDisplay()
            }
            if gesture.state == .ended && vertical == true {
                let speed = gesture.velocity(in: gesture.view).y
                if abs(delta.y) > 55 || abs(speed) > 600 { onStep?(delta.y < 0 ? 1 : -1) }
            }
        }

        @objc func pinch(_ gesture: UIPinchGestureRecognizer) {
            if gesture.state == .began { startingDistance = model.distance }
            if gesture.state == .changed {
                model.zoom(to: startingDistance / Float(gesture.scale))
                view?.setNeedsDisplay()
            }
        }
    }
}
