#if DEBUG
import Metal
import SceneKit
import UIKit
import XCTest
@testable import FitCheck

@MainActor
final class DiscoverySceneTests: XCTestCase {
    private func garment(_ name: String) throws -> PublishedGarment {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "onyougarment")
                                ?? Bundle.main.url(forResource: name, withExtension: "onyougarment"))
        return try PublishedGarmentPackage.decode(Data(contentsOf: url), sourceName: url.lastPathComponent)
    }

    func testChangingGarmentsKeepsReferenceCameraAndMetricGeometry() throws {
        let first = try garment("published-garment-v1")
        let second = try garment("OnYou-Sewn-Tee")
        let model = DiscoveryScene()
        model.present(first)
        let scene = try XCTUnwrap(model.scene)
        let body = try XCTUnwrap(scene.rootNode.childNode(withName: "authored-reference", recursively: false))
        let camera = try XCTUnwrap(model.cameraNode)
        let retired = try XCTUnwrap(scene.rootNode.childNode(withName: "published-garment", recursively: false))
        model.orbit(to: 0.8)
        model.zoom(to: 2.4)
        let cameraPosition = camera.simdPosition
        model.present(second)
        XCTAssertTrue(scene === model.scene)
        XCTAssertTrue(body === scene.rootNode.childNode(withName: "authored-reference", recursively: false))
        XCTAssertTrue(camera === model.cameraNode)
        XCTAssertEqual(camera.simdPosition, cameraPosition)
        // SceneKit may keep an internal reference until the next render transaction.
        XCTAssertNil(retired.parent, "The outgoing garment must not remain in the retained scene.")
        let actual = try XCTUnwrap(scene.rootNode.childNode(withName: "published-garment", recursively: false))
        XCTAssertFalse(actual === retired)
        XCTAssertEqual(actual.simdScale, SIMD3<Float>(repeating: 1))
        XCTAssertEqual(actual.simdPosition, second.placement.translation)
        XCTAssertEqual(actual.geometry?.sources(for: .vertex).first?.vectorCount, second.vertices.count)
        XCTAssertEqual(scene.rootNode.childNodes.filter { $0.name == "published-garment" }.count, 1)
    }

    func testUnavailablePublicationRemovesTheOldGarmentAndCanRecover() throws {
        let valid = try garment("prepared-tee-v2")
        let model = DiscoveryScene()
        model.present(valid)
        let body = model.scene?.rootNode.childNode(withName: "authored-reference", recursively: false)
        model.present(nil)
        XCTAssertNotNil(model.issue)
        XCTAssertNil(model.assetID)
        XCTAssertNil(model.scene?.rootNode.childNode(withName: "published-garment", recursively: false))
        model.present(valid)
        XCTAssertNil(model.issue)
        XCTAssertEqual(model.assetID, valid.publicationID)
        XCTAssertTrue(body === model.scene?.rootNode.childNode(withName: "authored-reference", recursively: false))
    }

    func testDifferentReferenceCannotSilentlyReplaceTheFeedAvatar() throws {
        let original = try garment("published-garment-v1")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: original.packageBytes) as? [String: Any])
        let reference = try PublishedGarmentPackage.authoredReference(variantB: true)
        var info = try XCTUnwrap(object["reference"] as? [String: Any])
        info["modelRevisionId"] = reference.target.id.uuidString.lowercased()
        info["name"] = reference.name
        info["heightM"] = reference.height
        info["bodySurfaceSha256"] = reference.target.geometrySHA256
        info["baseGarmentSurfaceSha256"] = reference.shortsSHA256
        object["reference"] = info
        object["garmentToReference"] = [1.0,0,0,0,0,1,0,0,0,0,1,0,0,reference.height * 1.5 / 1.8,0.055,1]
        let other = try PublishedGarmentPackage.decode(JSONSerialization.data(withJSONObject: object), sourceName: "other.onyougarment")
        let model = DiscoveryScene()
        model.present(original)
        let body = model.scene?.rootNode.childNode(withName: "authored-reference", recursively: false)
        model.present(other)
        XCTAssertTrue(model.issue?.contains("different reference") == true)
        XCTAssertNil(model.assetID)
        XCTAssertTrue(body === model.scene?.rootNode.childNode(withName: "authored-reference", recursively: false))
        XCTAssertNil(model.scene?.rootNode.childNode(withName: "published-garment", recursively: false))
    }

    func testNativeRenderingChangesWithoutBuildingAFeedOfScenes() throws {
        let first = try garment("published-garment-v1")
        let second = try garment("OnYou-Sewn-Tee")
        let model = DiscoveryScene()
        model.present(first)
        let scene = try XCTUnwrap(model.scene)
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = scene
        renderer.pointOfView = model.cameraNode
        renderer.autoenablesDefaultLighting = true
        func frame() throws -> Data {
            try XCTUnwrap(renderer.snapshot(atTime: 0, with: CGSize(width: 180, height: 240), antialiasingMode: .multisampling4X).pngData())
        }
        let front = try frame()
        model.present(second)
        let textured = try frame()
        XCTAssertNotEqual(front, textured)
        model.orbit(to: .pi)
        XCTAssertNotEqual(textured, try frame())
        model.zoom(to: 2.2)
        model.reset()
        XCTAssertEqual(model.yaw, 0)
        XCTAssertEqual(model.distance, 3.6)
        XCTAssertEqual(try frame(), textured)
        let start = ProcessInfo.processInfo.systemUptime
        for index in 0..<20 { model.present(index.isMultiple(of: 2) ? first : second) }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        print("DISCOVERY_SCENE_SWAP_20_SECONDS=\(elapsed)")
        XCTAssertTrue(model.scene === scene)
        XCTAssertEqual(scene.rootNode.childNodes.count, 4)
        XCTAssertLessThan(elapsed, 1, "Twenty small fixture swaps should not block the UI for a second.")
    }
}
#endif
