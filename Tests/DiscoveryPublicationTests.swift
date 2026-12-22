#if DEBUG
import Foundation
import XCTest
@testable import FitCheck

@MainActor
final class DiscoveryPublicationTests: XCTestCase {
    private let listingID = "8dd0c925-2920-499a-9f4e-faabf58e6001"
    private let secondListingID = "8dd0c925-2920-499a-9f4e-faabf58e6002"

    private func fixture(_ name: String = "published-garment-v1") throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "onyougarment")
                                ?? Bundle.main.url(forResource: name, withExtension: "onyougarment"))
        return try Data(contentsOf: url)
    }

    private func encoded(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    private func object(_ bytes: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    }

    private func envelope(_ bytes: Data, id: String? = nil, revision: Int = 1, withdrawn: Bool = false) throws -> [String: Any] {
        let garment = try PublishedGarmentPackage.decode(bytes, sourceName: "design-tee.onyougarment")
        let listing: [String: Any] = [
            "brandID": garment.brandID.uuidString.lowercased(), "brandName": garment.brandName, "brandDescription": "Independent label",
            "productID": garment.productID.uuidString.lowercased(), "productName": garment.productName, "description": "A visual preview",
            "productURL": "https://example.test/products/tee", "sizeID": garment.sizeID.uuidString.lowercased(), "sizeLabel": garment.sizeLabel
        ]
        let asset: [String: Any] = ["fileName": garment.sourceName, "byteLength": bytes.count,
                                    "sha256": PublishedGarmentPackage.sha256(bytes), "data": String(decoding: bytes, as: UTF8.self)]
        return ["format": "onyou-discovery-publication", "schemaVersion": 1, "id": id ?? listingID,
                "revision": revision, "updatedAt": "2026-01-01T12:00:00.013Z",
                "status": withdrawn ? "withdrawn" : "approved", "listing": listing, "asset": withdrawn ? NSNull() as Any : asset]
    }

    private func directory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func transfer(_ bytes: Data, to store: BrandGarmentStore, under root: URL, legacy: Bool = false) async throws {
        let file = root.appendingPathComponent(legacy ? "import.onyougarment" : "import.onyoudiscovery")
        try bytes.write(to: file, options: .atomic)
        await store.importPackage(at: file)
    }

    func testStrictEnvelopeRequiresPublicMetadataSafeURLsAndVerifiedInnerBytes() throws {
        let bytes = try fixture()
        let input = try envelope(bytes)
        XCTAssertEqual(try DiscoveryPublication.decode(encoded(input)).garment?.packageBytes, bytes)
        var cases: [[String: Any]] = [
            input.merging(["schemaVersion": 99]) { _, new in new },
            input.merging(["schemaVersion": true]) { _, new in new },
            input.merging(["patterns": []]) { _, new in new },
            input.merging(["status": "draft"]) { _, new in new },
            input.merging(["asset": NSNull()]) { _, new in new },
            input.merging(["status": "withdrawn"]) { _, new in new },
        ]
        let listing = try XCTUnwrap(input["listing"] as? [String: Any])
        for (field, value) in [("productName", "Bait and switch"), ("description", "line\nbreak"),
                               ("productURL", "http://example.test/tee"), ("productURL", "https://a:b@example.test/tee"),
                               ("productURL", "https:///no-authority")] {
            var changed = input
            changed["listing"] = listing.merging([field: value]) { _, new in new }
            cases.append(changed)
        }
        let asset = try XCTUnwrap(input["asset"] as? [String: Any])
        for patch in [["sha256": String(repeating: "0", count: 64)], ["fileName": "../private.onyougarment"], ["byteLength": 1]] as [[String: Any]] {
            var changed = input
            changed["asset"] = asset.merging(patch) { _, new in new }
            cases.append(changed)
        }
        var badInner = try object(bytes)
        badInner["schemaVersion"] = 99
        let badInnerBytes = try encoded(badInner)
        var intactOuter = input
        intactOuter["asset"] = asset.merging(["data": String(decoding: badInnerBytes, as: UTF8.self),
                                             "byteLength": badInnerBytes.count, "sha256": PublishedGarmentPackage.sha256(badInnerBytes)]) { _, new in new }
        cases.append(intactOuter)
        for invalid in cases { XCTAssertThrowsError(try DiscoveryPublication.decode(encoded(invalid))) }
        XCTAssertThrowsError(try DiscoveryPublication.decode(encoded(input).prefix(500)))
    }

    func testTwoApprovedAssetsAndLegacyGarmentSurviveFailuresUpdateWithdrawalAndRelaunch() async throws {
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let savedRoot = root.appendingPathComponent("store", isDirectory: true)
        let store = BrandGarmentStore(root: savedRoot)
        let first = try fixture()
        let second = try fixture("OnYou-Sewn-Tee")
        try await transfer(first, to: store, under: root, legacy: true)
        try await transfer(encoded(envelope(first)), to: store, under: root)
        let firstListing = try XCTUnwrap(store.discoveryListings.first)
        let firstAsset = store.discoveryAssetID(for: firstListing.id)
        try await transfer(encoded(envelope(first)), to: store, under: root)
        XCTAssertNil(store.error)
        XCTAssertEqual(store.discoveryAssetID(for: firstListing.id), firstAsset)
        try await transfer(encoded(envelope(second, id: secondListingID)), to: store, under: root)
        XCTAssertNil(store.error)
        XCTAssertEqual(store.discoveryListings.count, 2)
        let secondListing = try XCTUnwrap(store.discoveryListings.last)
        let firstGarment = try await store.discoveryGarment(for: firstListing)
        let secondGarment = try await store.discoveryGarment(for: secondListing)
        XCTAssertEqual(firstGarment?.packageBytes, first)
        XCTAssertEqual(secondGarment?.packageBytes, second)
        XCTAssertNotEqual(firstGarment?.surfaceSHA256, secondGarment?.surfaceSHA256)
        store.setDiscoverySaved(firstListing.id, saved: true)
        XCTAssertNil(store.error)

        var sameRevision = try envelope(first)
        var metadata = try XCTUnwrap(sameRevision["listing"] as? [String: Any])
        metadata["description"] = "Conflicting bytes with the exact same revision"
        sameRevision["listing"] = metadata
        try await transfer(encoded(sameRevision), to: store, under: root)
        XCTAssertEqual(store.error, PublishedGarmentFailure.conflict.localizedDescription)
        try await transfer(encoded(envelope(second, revision: 2)), to: store, under: root)
        XCTAssertEqual(store.error, PublishedGarmentFailure.identityChanged.localizedDescription)
        try await transfer(Data("{".utf8), to: store, under: root)
        XCTAssertEqual(store.error, PublishedGarmentFailure.malformed.localizedDescription)
        XCTAssertEqual(store.discoveryListings, [firstListing, secondListing])
        XCTAssertEqual(store.garments.first?.packageBytes, first)

        var updated = sameRevision
        updated["revision"] = 2
        try await transfer(encoded(updated), to: store, under: root)
        XCTAssertNil(store.error)
        XCTAssertEqual(store.discoveryListings.first?.listing.description, metadata["description"] as? String)
        XCTAssertEqual(store.discoveryListings.first?.revision, 2)
        XCTAssertEqual(store.savedDiscoveryIDs, [firstListing.id])
        try await transfer(encoded(envelope(first, revision: 3, withdrawn: true)), to: store, under: root)
        XCTAssertNil(store.error)
        let withdrawn = try XCTUnwrap(store.discoveryListings.first)
        XCTAssertTrue(withdrawn.isWithdrawn)
        try await transfer(encoded(updated), to: store, under: root)
        XCTAssertEqual(store.error, PublishedGarmentFailure.stale.localizedDescription)
        let reopened = BrandGarmentStore(root: savedRoot)
        XCTAssertEqual(reopened.discoveryListings, [withdrawn, secondListing])
        XCTAssertEqual(reopened.savedDiscoveryIDs, [firstListing.id])
        XCTAssertEqual(reopened.garments.first?.packageBytes, first)
        let missing = try await reopened.discoveryGarment(for: withdrawn)
        let kept = try await reopened.discoveryGarment(for: secondListing)
        XCTAssertNil(missing)
        XCTAssertEqual(kept?.packageBytes, second)
    }

    func testDamagedLocalAssetIsUnavailableUntilExactReimportRepairsIt() async throws {
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let savedRoot = root.appendingPathComponent("store", isDirectory: true)
        let bytes = try fixture()
        let publication = try encoded(envelope(bytes))
        let store = BrandGarmentStore(root: savedRoot)
        try await transfer(publication, to: store, under: root)
        let listing = try XCTUnwrap(store.discoveryListings.first)
        let id = try XCTUnwrap(store.discoveryAssetID(for: listing.id))
        let path = savedRoot.appendingPathComponent("discovery-assets/\(id.uuidString).onyougarment")
        try Data("short".utf8).write(to: path)
        let reopened = BrandGarmentStore(root: savedRoot)
        XCTAssertEqual(reopened.discoveryListings, [listing])
        do {
            _ = try await reopened.discoveryGarment(for: listing)
            XCTFail("A damaged asset must not be returned to the renderer.")
        } catch { XCTAssertEqual(error.localizedDescription, PublishedGarmentFailure.integrity.localizedDescription) }
        try await transfer(publication, to: reopened, under: root)
        XCTAssertNil(reopened.error)
        XCTAssertNotEqual(reopened.discoveryAssetID(for: listing.id), id)
        let restored = try await reopened.discoveryGarment(for: listing)
        XCTAssertEqual(restored?.packageBytes, bytes)
    }

    func testIndexWriteFailureDoesNotChangeSavedStateOrReplaceAnApprovedAsset() async throws {
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let savedRoot = root.appendingPathComponent("store", isDirectory: true)
        let store = BrandGarmentStore(root: savedRoot)
        let bytes = try fixture()
        try await transfer(encoded(envelope(bytes)), to: store, under: root)
        let listing = try XCTUnwrap(store.discoveryListings.first)
        let index = savedRoot.appendingPathComponent("discovery-index.plist")
        let persisted = try Data(contentsOf: index)
        try FileManager.default.removeItem(at: index)
        try FileManager.default.createDirectory(at: index, withIntermediateDirectories: false)
        store.setDiscoverySaved(listing.id, saved: true)
        XCTAssertNotNil(store.error)
        XCTAssertEqual(store.savedDiscoveryIDs, [])
        try await transfer(encoded(envelope(bytes, revision: 2)), to: store, under: root)
        XCTAssertNotNil(store.error)
        XCTAssertEqual(store.discoveryListings, [listing])
        let previous = try await store.discoveryGarment(for: listing)
        XCTAssertEqual(previous?.packageBytes, bytes)
        try FileManager.default.removeItem(at: index)
        try persisted.write(to: index)
        let reopened = BrandGarmentStore(root: savedRoot)
        XCTAssertEqual(reopened.discoveryListings, [listing])
        XCTAssertEqual(reopened.savedDiscoveryIDs, [])
    }
}
#endif
