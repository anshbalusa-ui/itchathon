#if DEBUG
import CryptoKit
import Foundation
import Metal
import SceneKit
import simd
import UIKit
import XCTest
@testable import FitCheck

final class PreparedGarmentTests: XCTestCase {
    private func fixture(_ name: String = "prepared-tee-v2") throws -> Data {
        let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "onyougarment"))
        return try Data(contentsOf: url)
    }

    private func object(_ bytes: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    }

    private func bytes(_ value: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
    }

    private func digest(_ value: Data) -> String {
        SHA256.hash(data: value).map { String(format: "%02x", $0) }.joined()
    }

    private func decode(_ data: Data) throws -> PublishedGarment {
        try PublishedGarmentPackage.decode(data, sourceName: "prepared-tee-v2.onyougarment")
    }

    func testPreparedFixtureUsesSamePatternSurfaceWithActualTextureAndRevision() throws {
        let original = try fixture()
        let garment = try decode(original)
        let legacy = try decode(fixture("published-garment-v1"))
        let prepared = try XCTUnwrap(garment.prepared)
        let texture = try XCTUnwrap(prepared.texture)
        XCTAssertEqual(garment.publicationID.uuidString, "40000000-0000-4000-8000-000000000011")
        XCTAssertEqual(garment.revisionID, legacy.revisionID)
        XCTAssertEqual(garment.sizeID, legacy.sizeID)
        XCTAssertEqual(garment.sizeLabel, "Roomy")
        XCTAssertEqual(prepared.source.kind, "licensed-pattern-fixture")
        XCTAssertEqual(prepared.referencePoseID, "authored-standing-v1")
        XCTAssertEqual(prepared.highShoulder, .zero)
        XCTAssertEqual(prepared.packageSHA256, digest(original))
        XCTAssertEqual(garment.surfaceSHA256, legacy.surfaceSHA256)
        XCTAssertEqual(garment.vertices.map(\.position), legacy.vertices.map(\.position))
        XCTAssertEqual(garment.indices, legacy.indices)
        XCTAssertEqual(texture.image.width, 256)
        XCTAssertEqual(texture.image.height, 256)
        XCTAssertEqual(texture.texcoords.count, garment.vertices.count)
        XCTAssertTrue(texture.texcoords.contains(where: { $0.y < 0.1 }))
        XCTAssertTrue(texture.texcoords.contains(where: { $0.y > 0.9 }))

        let node = PublishedGarmentScene.makeGarmentNode(for: garment, placement: garment.placement)
        let vertexSource = try XCTUnwrap(node.geometry?.sources(for: .vertex).first)
        let p = try XCTUnwrap(garment.vertices.first).position
        for i in 0..<3 {
            let actual = vertexSource.data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: vertexSource.dataOffset + i * 4, as: Float.self) }
            XCTAssertEqual(actual, p[i])
        }
        XCTAssertEqual(node.geometry?.sources(for: .texcoord).first?.vectorCount, garment.vertices.count)
        XCTAssertEqual(node.geometry?.elements.first?.primitiveCount, garment.indices.count / 3)
        XCTAssertEqual(node.position.y, 1.5, accuracy: 1e-6)
    }

    func testVersionCoordinatesAnchorAndCountsAreAdmittedDurably() throws {
        let original = try object(fixture())
        for (key, replacement) in [("schemaVersion", 99), ("schemaVersion", Int.max)] {
            var changed = original
            changed[key] = replacement
            XCTAssertThrowsError(try decode(bytes(changed))) { error in
                XCTAssertEqual(error as? PublishedGarmentFailure, .unsupportedVersion)
            }
        }
        for (key, value) in [("units", "mm"), ("front", "-Z"), ("up", "+Z"), ("handedness", "left")] {
            var changed = original
            var coordinates = try XCTUnwrap(changed["coordinates"] as? [String: Any])
            coordinates[key] = value
            changed["coordinates"] = coordinates
            XCTAssertThrowsError(try decode(bytes(changed))) { error in
                XCTAssertEqual(error as? PublishedGarmentFailure, .incompatible)
            }
        }
        var changed = original
        changed["referencePose"] = "seated"
        XCTAssertThrowsError(try decode(bytes(changed)))
        changed = original
        changed["anchors"] = ["highShoulder": [0, 0.05, 0]]
        XCTAssertThrowsError(try decode(bytes(changed)))
        changed = original
        var geometry = try XCTUnwrap(changed["geometry"] as? [String: Any])
        geometry["vertexCount"] = 50_001
        changed["geometry"] = geometry
        XCTAssertThrowsError(try decode(bytes(changed))) { error in
            XCTAssertEqual(error as? PublishedGarmentFailure, .limit)
        }
        geometry["vertexCount"] = Int.max
        changed["geometry"] = geometry
        XCTAssertThrowsError(try decode(bytes(changed)))
    }

    func testTextureMissingOrCorruptCannotRenderWithFallbackColor() throws {
        let original = try object(fixture())
        let material = try XCTUnwrap(original["visualMaterial"] as? [String: Any])
        let texture = try XCTUnwrap(material["texture"] as? [String: Any])
        let raw = try XCTUnwrap(Data(base64Encoded: try XCTUnwrap(texture["data"] as? String)))
        func withTexture(_ replacement: Any?) -> [String: Any] {
            var root = original
            var replacementMaterial = material
            replacementMaterial["texture"] = replacement
            root["visualMaterial"] = replacementMaterial
            return root
        }
        func PNG(_ data: Data) -> [String: Any] {
            ["format": "png", "sha256": digest(data), "byteLength": data.count, "data": data.base64EncodedString()]
        }
        for invalid in [withTexture(nil), withTexture(NSNull()), withTexture(["path": "missing.png"]), withTexture(PNG(raw.dropLast(12)))] {
            XCTAssertThrowsError(try decode(bytes(invalid))) { error in
                XCTAssertEqual(error as? PublishedGarmentFailure, .texture)
            }
        }
        var wrongHash = texture
        wrongHash["sha256"] = String(repeating: "0", count: 64)
        XCTAssertThrowsError(try decode(bytes(withTexture(wrongHash)))) { error in
            XCTAssertEqual(error as? PublishedGarmentFailure, .integrity)
        }
        var oversized = raw
        oversized.replaceSubrange(16..<20, with: [0, 0, 16, 0]) // 4096px; rejected before any image decode.
        XCTAssertThrowsError(try decode(bytes(withTexture(PNG(oversized))))) { error in
            XCTAssertEqual(error as? PublishedGarmentFailure, .limit)
        }
    }

    func testMeshAndUVRequireMatchingBytesEvenWithRecomputedHash() throws {
        let original = try object(fixture())
        var geometry = try XCTUnwrap(original["geometry"] as? [String: Any])
        let inner = try XCTUnwrap(geometry["data"] as? String)
        let mesh = try object(Data(inner.utf8))
        func changed(_ edit: (inout [String: Any]) throws -> Void) throws -> Data {
            var root = original
            var altered = mesh
            try edit(&altered)
            let inner = try bytes(altered)
            geometry["data"] = String(decoding: inner, as: UTF8.self)
            geometry["byteLength"] = inner.count
            geometry["sha256"] = digest(inner)
            root["geometry"] = geometry
            return try bytes(root)
        }
        XCTAssertThrowsError(try decode(changed { $0["texcoords"] = [0.5, 0.5] }))
        XCTAssertThrowsError(try decode(changed {
            var texcoords = try XCTUnwrap($0["texcoords"] as? [Double])
            texcoords[1] = -0.1
            $0["texcoords"] = texcoords
        }))
        XCTAssertThrowsError(try decode(changed {
            var indices = try XCTUnwrap($0["indices"] as? [Int])
            indices[1] = indices[0]
            $0["indices"] = indices
        }))
        XCTAssertThrowsError(try decode(changed {
            var positions = try XCTUnwrap($0["positions"] as? [Double])
            positions[0] += 0.000_01
            $0["positions"] = positions
        })) { error in
            XCTAssertEqual(error as? PublishedGarmentFailure, .integrity)
        }
    }

    func testUntexturedPreparedAssetDoesNotInventMaterialOrChangeLegacySurface() throws {
        let legacy = try object(fixture("published-garment-v1"))
        var root = try object(fixture())
        root["geometry"] = legacy["geometry"]
        root["visualMaterial"] = ["color": "#779988", "name": NSNull(), "texture": NSNull()]
        let garment = try decode(bytes(root))
        let prepared = try XCTUnwrap(garment.prepared)
        XCTAssertNil(prepared.texture)
        XCTAssertNil(prepared.materialName)
        XCTAssertEqual(garment.surfaceSHA256, try decode(fixture("published-garment-v1")).surfaceSHA256)
        let node = PublishedGarmentScene.makeGarmentNode(for: garment, placement: garment.placement)
        XCTAssertTrue(node.geometry?.sources(for: .texcoord).isEmpty == true)
    }

    func testRegisteredSyntheticUSDZPlacementIsRigidAndFailsClosedForStaleOrUnverifiedEvidence() throws {
        let garment = try decode(fixture())
        let avatar = try XCTUnwrap(Bundle.main.url(forResource: "synthetic-avatar-a", withExtension: "usdz", subdirectory: "OnYouTryOnFixtures"))
        let record = AvatarScanRecord(id: UUID(), date: Date(), referenceHeightCM: 180, capturedHeightM: 1.8,
                                      widthM: 0.6, depthM: 0.3, imageCount: 80, completedPasses: 1,
                                      sha256: try AvatarScanStore.digest(avatar), usesDepthScale: true)
        let asset = AvatarScanAsset(record: record, url: avatar)
        let origin = SIMD3<Double>(0.2, 1.51, -0.04)
        func evidence(version: Int = 1, hash: String? = nil, units: Double = 1, scale: String = "Known authored-fixture meter dimensions",
                      pose: PublishedPreviewTarget.Pose = .registeredStanding, front: SIMD3<Double> = SIMD3(1, 0, 0),
                      shoulder: SIMD3<Double>? = SIMD3(0.2, 1.51, -0.04)) -> PublishedPreviewTarget.PersonalRegistration {
            .init(schemaVersion: version, avatarID: record.id, avatarSHA256: hash ?? record.sha256,
                  metersPerSceneUnit: units, independentScaleEvidence: scale, pose: pose, region: .upperTorso,
                  frame: .init(frameID: "registered-fixture-v1", provenance: "Known synthetic fixture transform",
                               right: SIMD3(0, 0, -1), up: SIMD3(0, 1, 0), front: front, highShoulder: shoulder),
                  bounds: .init(minimum: SIMD3(-0.5, 0, -0.5), maximum: SIMD3(0.5, 1.8, 0.5)))
        }
        guard case .personal(let placement) = garment.placement(for: asset, registration: evidence()) else {
            return XCTFail("Known registration for the exact synthetic file should be admitted")
        }
        XCTAssertEqual(placement.transformed(.zero), origin)
        for (first, last) in zip(garment.vertices.prefix(24), garment.vertices.suffix(24)) {
            let a = SIMD3<Double>(first.position), b = SIMD3<Double>(last.position)
            let world = placement.transformed(a)
            XCTAssertLessThan(simd_length(world - (SIMD3(a.z, a.y, -a.x) + origin)), 1e-12)
            XCTAssertEqual(simd_distance(world, placement.transformed(b)), simd_distance(a, b), accuracy: 1e-12)
        }
        let node = PublishedGarmentScene.makeGarmentNode(for: garment, placement: placement)
        XCTAssertEqual(node.simdPosition, SIMD3<Float>(origin))
        for (registered, reason) in [
            (evidence(version: 2), PublishedPreviewTarget.Issue.incompatibleRegistration),
            (evidence(hash: String(repeating: "0", count: 64)), .incompatibleRegistration),
            (evidence(units: 0.001), .insufficientScaleEvidence), (evidence(scale: " "), .insufficientScaleEvidence),
            (evidence(pose: .unsupported), .unsupportedPose), (evidence(front: SIMD3(-1, 0, 0)), .insufficientOrientationEvidence),
            (evidence(shoulder: nil), .missingPlacementInformation), (evidence(shoulder: SIMD3(0.2, 2, -0.04)), .invalidPlacement)
        ] {
            guard case .unavailable(let issues) = garment.placement(for: asset, registration: registered) else { return XCTFail("Unexpected placement for \(reason)") }
            XCTAssertEqual(issues, [reason])
        }
        guard case .unavailable(let noRegistration) = garment.placement(for: asset, registration: nil) else { return XCTFail("A saved scan alone is not enough") }
        XCTAssertTrue(noRegistration.contains(.insufficientScaleEvidence))
        let other = try XCTUnwrap(Bundle.main.url(forResource: "synthetic-avatar-b", withExtension: "usdz", subdirectory: "OnYouTryOnFixtures"))
        guard case .unavailable(let wrongGeometry) = garment.placement(for: .init(record: record, url: other), registration: evidence()) else {
            return XCTFail("Another file with this registration must not reach the viewer")
        }
        XCTAssertEqual(wrongGeometry, [.invalidGeometry])
        let legacy = try decode(fixture("published-garment-v1"))
        guard case .unavailable(let legacyIssues) = legacy.placement(for: asset, registration: evidence()) else { return XCTFail("Legacy publication must not acquire personal placement") }
        XCTAssertEqual(legacyIssues, [.unsupportedGarment])
    }

    @MainActor
    func testPreparedImportPreservesAcknowledgedPackageAfterFailureAndReopen() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let incoming = root.appendingPathComponent("prepared.onyougarment")
        let saved = root.appendingPathComponent("published", isDirectory: true)
        let original = try fixture()
        try original.write(to: incoming)
        let store = BrandGarmentStore(root: saved)
        await store.importPackage(at: incoming)
        XCTAssertNil(store.error)
        let admitted = try XCTUnwrap(store.garments.first)
        await store.importPackage(at: incoming)
        XCTAssertEqual(store.garments.map(\.id), [admitted.id])
        var invalid = try object(original)
        invalid["schemaVersion"] = 3
        try bytes(invalid).write(to: incoming)
        await store.importPackage(at: incoming)
        XCTAssertNotNil(store.error)
        let restored = try XCTUnwrap(BrandGarmentStore(root: saved).garments.first)
        XCTAssertEqual(restored.id, admitted.id)
        XCTAssertEqual(restored.packageBytes, original)
        XCTAssertEqual(restored.prepared?.texture?.sha256, admitted.prepared?.texture?.sha256)
    }

    @MainActor
    func testConvertedOBJWithNativeStoreAndRenderer() async throws {
        guard let export = Bundle(for: Self.self).url(forResource: "OnYou-MVP", withExtension: "onyougarment") else {
            throw XCTSkip("Stage the exact output of Tools/PreparedGarment/verify_export.py in this test bundle.")
        }
        let garment = try await importAndReopenAfterDamagedReplacement(export)
        let source = try decode(fixture())
        let prepared = try XCTUnwrap(garment.prepared)
        let texture = try XCTUnwrap(prepared.texture)
        let sourceTexture = try XCTUnwrap(source.prepared?.texture)
        XCTAssertEqual(garment.publicationID.uuidString, "40000000-0000-4000-8000-000000000031")
        XCTAssertEqual(garment.revisionID.uuidString, "40000000-0000-4000-8000-000000000033")
        XCTAssertEqual(garment.sizeID, source.sizeID)
        XCTAssertEqual(garment.sizeLabel, "Roomy")
        XCTAssertEqual(prepared.highShoulder, .zero)
        XCTAssertEqual(prepared.referencePoseID, "authored-standing-v1")
        XCTAssertEqual(texture.sha256, sourceTexture.sha256)
        XCTAssertEqual(garment.indices.count, 4_050 * 3)
        XCTAssertEqual(garment.indices.count, source.indices.count)
        for (corner, (a, b)) in zip(garment.indices, source.indices).enumerated() {
            let converted = garment.vertices[Int(a)], expected = source.vertices[Int(b)]
            guard simd_distance(converted.position, expected.position) <= 1e-6,
                  simd_distance(converted.normal, expected.normal) <= 1e-6,
                  texture.texcoords[Int(a)] == sourceTexture.texcoords[Int(b)] else {
                return XCTFail("Decoded position, winding, normal or UV changed at triangle corner \(corner)")
            }
        }

        try verifyRenderedScene(garment, extents: SIMD3(0.792, 0.7625, 0.313742188), label: "converted-OBJ-native")
    }

    @MainActor
    func testSewnTeeWithNativeStoreAndRenderer() async throws {
        let bundle = Bundle(for: Self.self)
        guard let export = bundle.url(forResource: "OnYou-Sewn-Tee", withExtension: "onyougarment") else {
            throw XCTSkip("Stage the exact sewn package and preview-receipt.json in this test bundle.")
        }
        struct Receipt: Decodable {
            let packageSha256: String
            let geometrySha256: String
            let surfaceSha256: String
            let pngSha256: String
            let extentsM: SIMD3<Float>
            let vertices: Int
            let triangles: Int
        }
        let receiptURL = try XCTUnwrap(bundle.url(forResource: "preview-receipt", withExtension: "json"))
        let receipt = try JSONDecoder().decode(Receipt.self, from: Data(contentsOf: receiptURL))
        let garment = try await importAndReopenAfterDamagedReplacement(export)
        let prepared = try XCTUnwrap(garment.prepared)
        let texture = try XCTUnwrap(prepared.texture)
        XCTAssertEqual(garment.publicationID.uuidString, "40000000-0000-4000-8000-000000000041")
        XCTAssertEqual(garment.revisionID.uuidString, "40000000-0000-4000-8000-000000000043")
        XCTAssertEqual(garment.sizeID.uuidString, "87B2596D-E5E3-48E7-9E34-4E6E7D186D22")
        XCTAssertEqual(garment.sizeSpecificationRevisionID.uuidString, "8DEE9D49-D854-4756-BFBC-563C6309F511")
        XCTAssertEqual(garment.sizeLabel, "Base")
        XCTAssertEqual(prepared.highShoulder, .zero)
        XCTAssertEqual(prepared.referencePoseID, "authored-standing-v1")
        XCTAssertEqual(prepared.source.sha256, "e209c38bc25542f74ae5befcc00bcc33b90ea88aad0cdb798a7f4b4e3a5239e7")
        XCTAssertEqual(prepared.packageSHA256, receipt.packageSha256)
        XCTAssertEqual(garment.geometrySHA256, receipt.geometrySha256)
        XCTAssertEqual(garment.surfaceSHA256, receipt.surfaceSha256)
        XCTAssertEqual(texture.sha256, receipt.pngSha256)
        XCTAssertEqual(garment.vertices.count, receipt.vertices)
        XCTAssertEqual(garment.indices.count, receipt.triangles * 3)
        try verifyRenderedScene(garment, extents: receipt.extentsM, label: "sewn-tee-native")
    }

    @MainActor
    private func importAndReopenAfterDamagedReplacement(_ export: URL) async throws -> PublishedGarment {
        let original = try Data(contentsOf: export)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BrandGarmentStore(root: root)
        await store.importPackage(at: export)
        XCTAssertNil(store.error)
        let accepted = try XCTUnwrap(store.garments.first)

        var invalid = try object(original)
        var material = try XCTUnwrap(invalid["visualMaterial"] as? [String: Any])
        material.removeValue(forKey: "texture")
        invalid["visualMaterial"] = material
        let invalidURL = root.appendingPathComponent("damaged.onyougarment")
        try bytes(invalid).write(to: invalidURL)
        await store.importPackage(at: invalidURL)
        XCTAssertEqual(store.error, PublishedGarmentFailure.texture.errorDescription)

        let reopened = BrandGarmentStore(root: root).garments
        XCTAssertEqual(reopened.map(\.id), [accepted.id])
        let garment = try XCTUnwrap(reopened.first)
        XCTAssertEqual(garment.packageBytes, original)
        XCTAssertEqual(garment.prepared?.packageSHA256, digest(original))
        return garment
    }

    @MainActor
    private func verifyRenderedScene(_ garment: PublishedGarment, extents: SIMD3<Float>, label: String) throws {
        let scene = PublishedGarmentScene.make(for: garment)
        let node = try XCTUnwrap(scene.rootNode.childNode(withName: "published-garment", recursively: false))
        let camera = try XCTUnwrap(scene.rootNode.childNode(withName: "published-garment-camera", recursively: false))
        let bounds = node.boundingBox
        XCTAssertEqual(bounds.max.x - bounds.min.x, extents.x, accuracy: 1e-6)
        XCTAssertEqual(bounds.max.y - bounds.min.y, extents.y, accuracy: 1e-6)
        XCTAssertEqual(bounds.max.z - bounds.min.z, extents.z, accuracy: 1e-6)
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        renderer.autoenablesDefaultLighting = true
        func capture(_ name: String) throws -> Data {
            let image = renderer.snapshot(atTime: 0, with: CGSize(width: 420, height: 420), antialiasingMode: .none)
            let evidence = XCTAttachment(image: image)
            evidence.name = name
            evidence.lifetime = .keepAlways
            add(evidence)
            return try XCTUnwrap(image.pngData())
        }
        let front = try capture("\(label)-front")
        camera.position.z = -2.8
        camera.eulerAngles.y = .pi
        let back = try capture("\(label)-back")
        node.isHidden = true
        XCTAssertNotEqual(try capture("\(label)-hidden"), back)
        node.isHidden = false
        XCTAssertEqual(try capture("\(label)-shown"), back)
        XCTAssertNotEqual(front, back)
    }
}
#endif
