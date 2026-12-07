#if DEBUG
import CryptoKit
import Foundation
import SceneKit
import simd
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
        let garment = try PublishedGarmentPackage.decode(bytes, sourceName: "published-garment-v1.onyougarment")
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

    func testAuthoredPreviewAndRegisteredNonpersonalRotationPreserveImportedGarmentDimensions() throws {
        let garment = try PublishedGarmentPackage.decode(fixture(), sourceName: "published-garment-v1.onyougarment")
        let authored = garment.previewTarget
        XCTAssertEqual(authored.id, garment.referenceModelID)
        XCTAssertEqual(authored.geometrySHA256, garment.bodySurfaceSHA256)
        guard case .authoredReference(let placement) = authored.admit(.tee) else { return XCTFail("Expected exact authored reference") }
        XCTAssertEqual(placement.transformed(.zero).y, 1.5, accuracy: 1e-12)

        // Independent fixture truth: +90° around Y, then a known translation.
        let delta = SIMD3<Double>(0.32, -0.12, 0.24)
        func truth(_ p: SIMD3<Double>) -> SIMD3<Double> { SIMD3(p.z, p.y, -p.x) + delta }
        let points = garment.reference.vertices.map { truth(SIMD3<Double>($0.position)) }
        let bounds = PublishedPreviewTarget.Bounds(
            minimum: points.reduce(SIMD3(repeating: .infinity), simd_min),
            maximum: points.reduce(SIMD3(repeating: -.infinity), simd_max)
        )
        let fixtureTarget = PublishedPreviewTarget(
            id: UUID(), geometrySHA256: try digest(JSONEncoder().encode(points)), source: .nonpersonalFixture,
            integrity: .admittedIndexedSurface, unit: .meters, scale: .fixtureMeters, pose: .registeredStanding, region: .upperTorso,
            registration: .init(frameID: "rotated-authored-fixture", provenance: "Known fixture transform",
                                right: SIMD3(0, 0, -1), up: SIMD3(0, 1, 0), front: SIMD3(1, 0, 0),
                                highShoulder: truth(placement.transformed(.zero))), bounds: bounds
        )
        guard case .illustrativeFixture(let rotated) = fixtureTarget.admit(.tee) else { return XCTFail("Expected nonpersonal placement") }
        let vertices = garment.vertices
        for (first, last) in zip(vertices.prefix(32), vertices.suffix(32)) {
            let a = SIMD3<Double>(first.position), b = SIMD3<Double>(last.position)
            XCTAssertLessThan(simd_length(rotated.transformed(a) - truth(placement.transformed(a))), 1e-12)
            XCTAssertEqual(simd_distance(rotated.transformed(a), rotated.transformed(b)), simd_distance(a,b), accuracy: 1e-12)
        }
    }

    func testPreviewAbstainsForContradictoryOrMissingEvidenceAndInvalidSources() throws {
        let bytes = try fixture()
        let target = try PublishedGarmentPackage.decode(bytes, sourceName: "published-garment-v1.onyougarment").previewTarget
        func rejects(_ target: PublishedPreviewTarget, _ issues: [PublishedPreviewTarget.Issue], category: PublishedPreviewTarget.Category = .tee, line: UInt = #line) {
            guard case .unavailable(let reasons) = target.admit(category) else { return XCTFail("Unexpected placement", line: line) }
            XCTAssertEqual(Set(reasons), Set(issues), line: line)
        }
        var variant = target
        variant.unit = .unknown; variant.scale = .unknown
        rejects(variant, [.insufficientScaleEvidence])
        variant = target; variant.registration?.front = SIMD3(0, 0, -1)
        rejects(variant, [.insufficientOrientationEvidence])
        variant = target; variant.registration?.right = SIMD3(1, 0, 0.1)
        rejects(variant, [.insufficientOrientationEvidence])
        variant = target; variant.registration?.up = SIMD3(0, 1.01, 0)
        rejects(variant, [.insufficientOrientationEvidence])
        variant = target; variant.pose = .unsupported
        rejects(variant, [.unsupportedPose])
        variant = target; variant.registration?.highShoulder = nil
        rejects(variant, [.missingPlacementInformation])
        variant = target; variant.registration?.highShoulder = SIMD3(0, 3, 0)
        rejects(variant, [.invalidPlacement])
        variant = target; variant.integrity = .invalid
        rejects(variant, [.invalidGeometry])
        variant = target; variant.source = .proceduralIllustration
        rejects(variant, [.unsupportedAvatarGeometry])
        variant.source = .statisticalCompletion
        rejects(variant, [.unsupportedAvatarGeometry])
        rejects(target, [.unsupportedGarment], category: .unsupported)

        // Metadata-only nonpersonal test value; never saved as a scan.
        let record = AvatarScanRecord(id: UUID(), date: Date(), referenceHeightCM: 180, capturedHeightM: 1.8,
                                      widthM: 0.6, depthM: 0.3, imageCount: 80, completedPasses: 1,
                                      sha256: digest(bytes), usesDepthScale: true)
        let scan = PublishedPreviewTarget.savedScan(record)
        XCTAssertEqual(scan.id, record.id)
        XCTAssertEqual(scan.geometrySHA256, record.sha256)
        XCTAssertEqual(scan.scale, .unverifiedDepthEstimate)
        rejects(scan, [.insufficientScaleEvidence, .insufficientOrientationEvidence, .unsupportedPose, .missingPlacementInformation])
    }

    func testSharedSurfaceHashFixtureMatchesCanonicalLittleEndianBytes() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "surface-hash-v1", withExtension: "json"))
        try PublishedGarmentPackage.verifySurfaceHashFixture(Data(contentsOf: url))
    }

    func testApprovalBooleanAndDateOrderingAreStrictButFractionalISOIsAccepted() throws {
        var package = try packageObject()
        let timestamp = "2025-02-03T04:05:06.123Z"
        package["createdAt"] = timestamp
        var approval = try XCTUnwrap(package["approval"] as? [String: Any])
        approval["approvedAt"] = timestamp
        package["approval"] = approval
        XCTAssertNoThrow(try PublishedGarmentPackage.decode(data(package), sourceName: "fractional.onyougarment"))

        approval["approved"] = NSNumber(value: 1)
        package["approval"] = approval
        XCTAssertThrowsError(try PublishedGarmentPackage.decode(data(package), sourceName: "number-not-bool.onyougarment"))

        approval["approved"] = true
        approval["approvedAt"] = "2025-02-03T04:05:07Z"
        package["approval"] = approval
        XCTAssertThrowsError(try PublishedGarmentPackage.decode(data(package), sourceName: "future-approval.onyougarment"))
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
        XCTAssertThrowsError(try PublishedGarmentPackage.decode(data(package), sourceName: "bad-normal.onyougarment"))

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
        XCTAssertThrowsError(try PublishedGarmentPackage.decode(data(package), sourceName: "repeated-index.onyougarment"))
    }

    func testUnknownFieldsAndOversizedEnvelopeAreRejected() throws {
        let bytes = try fixture()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        object["unexpected"] = true
        let unknown = try JSONSerialization.data(withJSONObject: object)
        XCTAssertThrowsError(try PublishedGarmentPackage.decode(unknown, sourceName: "unknown.onyougarment"))
        XCTAssertThrowsError(try PublishedGarmentPackage.decode(Data(repeating: 0, count: 8 * 1_048_576 + 1), sourceName: "large.onyougarment"))
    }

    @MainActor
    func testAtomicBrandStoreReopensVerifiedPackageAndRejectedReplacementPreservesIt() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("input.onyougarment")
        let savedRoot = directory.appendingPathComponent("store", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try fixture().write(to: input)
        let first = BrandGarmentStore(root: savedRoot)
        await first.importPackage(at: input)
        XCTAssertNil(first.error)
        let garment = try XCTUnwrap(first.garments.first)
        let localID = garment.localID
        XCTAssertNotEqual(localID, garment.publicationID)
        var corrupted = try fixture()
        corrupted[corrupted.count / 2] ^= 1
        try corrupted.write(to: input)
        await first.importPackage(at: input)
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
