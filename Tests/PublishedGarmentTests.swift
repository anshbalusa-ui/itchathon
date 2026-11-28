#if DEBUG
import CryptoKit
import Foundation
import SceneKit
import XCTest
@testable import FitCheck

final class PublishedGarmentTests: XCTestCase {
    private func fixture() throws -> Data {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "published-garment-v1", withExtension: "onyougarment"))
        return try Data(contentsOf: url)
    }

    private func packageObject() throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: fixture()) as? [String: Any])
    }

    private func data(_ package: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: package, options: [.sortedKeys])
    }

    private func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func testSharedStudioFixtureAdmitsSceneAndReopensExactPackageIdentity() throws {
        let bytes = try fixture()
        let garment = try PublishedGarmentPackage1.decode(bytes, sourceName: "published-garment-v1.onyougarment")
        XCTAssertEqual(garment.packageBytes, bytes)
        let package = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        let geometry = try XCTUnwrap(package["geometry"] as? [String: Any])
        XCTAssertEqual(garment.vertices.count, try XCTUnwrap(geometry["vertexCount"] as? Int))
        XCTAssertEqual(garment.indices.count, try XCTUnwrap(geometry["indexCount"] as? Int))
        XCTAssertEqual(garment.translation.z, 0.055, accuracy: 0.000_001)
        XCTAssertFalse(garment.vertices.isEmpty)
        XCTAssertFalse(garment.indices.isEmpty)
        XCTAssertEqual(garment.publicationID.uuidString.lowercased(), "40000000-0000-4000-8000-000000000001")
        XCTAssertEqual(garment.geometryID.uuidString.lowercased(), "40000000-0000-4000-8000-000000000002")
        XCTAssertEqual(garment.brandID.uuidString.lowercased(), "40000000-0000-4000-8000-000000000003")
        let scene = PublishedGarmentScene.make(for: garment)
        for name in ["authored-reference", "authored-base-garment", "published-garment"] {
            XCTAssertNotNil(scene.rootNode.childNode(withName: name, recursively: false))
        }
        let renderedGarment = try XCTUnwrap(scene.rootNode.childNode(withName: "published-garment", recursively: false))
        XCTAssertEqual(renderedGarment.geometry?.sources(for: .vertex).first?.vectorCount, garment.vertices.count)
        XCTAssertEqual(renderedGarment.geometry?.elements.first?.primitiveCount, garment.indices.count / 3)
        XCTAssertEqual(renderedGarment.position.z, 0.055, accuracy: 0.000_001)
    }

    func testSharedSurfaceHashFixtureMatchesCanonicalLittleEndianBytes() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "surface-hash-v1", withExtension: "json"))
        try PublishedGarmentPackage1.verifySurfaceHashFixture(Data(contentsOf: url))
    }

    func testApprovalBooleanAndDateOrderingAreStrictButFractionalISOIsAccepted() throws {
        var package = try packageObject()
        let timestamp = "2025-02-03T04:05:06.123Z"
        package["createdAt"] = timestamp
        var approval = try XCTUnwrap(package["approval"] as? [String: Any])
        approval["approvedAt"] = timestamp
        package["approval"] = approval
        XCTAssertNoThrow(try PublishedGarmentPackage1.decode(data(package), sourceName: "fractional.onyougarment"))

        approval["approved"] = NSNumber(value: 1)
        package["approval"] = approval
        XCTAssertThrowsError(try PublishedGarmentPackage1.decode(data(package), sourceName: "number-not-bool.onyougarment"))

        approval["approved"] = true
        approval["approvedAt"] = "2025-02-03T04:05:07Z"
        package["approval"] = approval
        XCTAssertThrowsError(try PublishedGarmentPackage1.decode(data(package), sourceName: "future-approval.onyougarment"))
    }

    func testMeshNormalsAndTopologyAreRejectedAfterEnvelopeDigestIsRecomputed() throws {
        var package = try packageObject()
        var geometry = try XCTUnwrap(package["geometry"] as? [String: Any])
        let source = try XCTUnwrap(geometry["data"] as? String).data(using: .utf8)!
        var mesh = try XCTUnwrap(JSONSerialization.jsonObject(with: source) as? [String: Any])
        var normals = try XCTUnwrap(mesh["normals"] as? [Double])
        for index in 0..<3 { normals[index] = 0 }
        mesh["normals"] = normals
        var changed = try JSONSerialization.data(withJSONObject: mesh, options: [.sortedKeys])
        geometry["data"] = String(data: changed, encoding: .utf8)
        geometry["byteLength"] = changed.count
        geometry["sha256"] = digest(changed)
        package["geometry"] = geometry
        XCTAssertThrowsError(try PublishedGarmentPackage1.decode(data(package), sourceName: "bad-normal.onyougarment"))

        package = try packageObject()
        geometry = try XCTUnwrap(package["geometry"] as? [String: Any])
        let original = try XCTUnwrap(geometry["data"] as? String).data(using: .utf8)!
        mesh = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [String: Any])
        var indices = try XCTUnwrap(mesh["indices"] as? [Int])
        indices[1] = indices[0]
        mesh["indices"] = indices
        changed = try JSONSerialization.data(withJSONObject: mesh, options: [.sortedKeys])
        geometry["data"] = String(data: changed, encoding: .utf8)
        geometry["byteLength"] = changed.count
        geometry["sha256"] = digest(changed)
        package["geometry"] = geometry
        XCTAssertThrowsError(try PublishedGarmentPackage1.decode(data(package), sourceName: "repeated-index.onyougarment"))
    }

    func testUnknownFieldsAndOversizedEnvelopeAreRejected() throws {
        let bytes = try fixture()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        object["unexpected"] = true
        let unknown = try JSONSerialization.data(withJSONObject: object)
        XCTAssertThrowsError(try PublishedGarmentPackage1.decode(unknown, sourceName: "unknown.onyougarment"))
        XCTAssertThrowsError(try PublishedGarmentPackage1.decode(Data(repeating: 0, count: 8 * 1_048_576 + 1), sourceName: "large.onyougarment"))
    }

    @MainActor
    func testAtomicBrandStoreReopensVerifiedPackageAndRejectedReplacementPreservesIt() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("input.onyougarment")
        let savedRoot = directory.appendingPathComponent("store", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try fixture().write(to: input)
        let first = BrandGarmentStore(root: savedRoot)
        first.importPackage(at: input)
        XCTAssertNil(first.error)
        let garment = try XCTUnwrap(first.garments.first)
        let localID = garment.localID
        XCTAssertNotEqual(localID, garment.publicationID)
        var corrupted = try fixture()
        corrupted[corrupted.count / 2] ^= 1
        try corrupted.write(to: input)
        first.importPackage(at: input)
        XCTAssertNotNil(first.error)
        XCTAssertEqual(first.garments.map(\.localID), [localID])
        let reopened = BrandGarmentStore(root: savedRoot)
        let restored = try XCTUnwrap(reopened.garments.first)
        XCTAssertEqual(restored.localID, localID)
        XCTAssertEqual(restored.publicationID, garment.publicationID)
        XCTAssertEqual(restored.brandID, garment.brandID)
        XCTAssertEqual(restored.productID, garment.productID)
        XCTAssertEqual(restored.revisionID, garment.revisionID)
        XCTAssertEqual(restored.sizeID, garment.sizeID)
        XCTAssertEqual(restored.geometryID, garment.geometryID)
        XCTAssertEqual(restored.geometrySHA256, garment.geometrySHA256)
        XCTAssertEqual(restored.surfaceSHA256, garment.surfaceSHA256)
        XCTAssertEqual(restored.packageBytes, try fixture())
    }
}
#endif
