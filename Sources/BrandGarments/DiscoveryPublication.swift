import Foundation

struct DiscoveryMetadata: Codable, Sendable, Equatable {
    let brandID: UUID
    let brandName: String
    let brandDescription: String
    let productID: UUID
    let productName: String
    let description: String
    let productURL: String?
    let sizeID: UUID
    let sizeLabel: String
}

enum DiscoveryPublicationStatus: String, Codable, Sendable {
    case approved
    case withdrawn
}

struct DiscoveryListing: Codable, Sendable, Identifiable, Equatable {
    let id: UUID
    let revision: Int
    let status: DiscoveryPublicationStatus
    let updatedAt: String
    let listing: DiscoveryMetadata

    var isWithdrawn: Bool { status == .withdrawn }
}

struct ValidatedDiscoveryPublication: Sendable {
    let listing: DiscoveryListing
    let garment: PublishedGarment?
    let assetSHA256: String?
    let envelopeSHA256: String
    let envelopeByteLength: Int
}

enum DiscoveryPublication {
    static let maximumEnvelopeBytes = 12 * 1_048_576
    private static let maximumDescriptionLength = 2_000
    private static let rootKeys: Set<String> = ["format", "schemaVersion", "id", "revision", "status", "updatedAt", "listing", "asset"]
    private static let listingKeys: Set<String> = ["brandID", "brandName", "brandDescription", "productID", "productName", "description", "productURL", "sizeID", "sizeLabel"]
    private static let assetKeys: Set<String> = ["fileName", "byteLength", "sha256", "data"]

    static func isEnvelope(_ bytes: Data) -> Bool {
        guard let root = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { return false }
        return root["format"] as? String == "onyou-discovery-publication"
    }

    static func decode(_ bytes: Data) throws -> ValidatedDiscoveryPublication {
        guard bytes.count <= maximumEnvelopeBytes else { throw PublishedGarmentFailure.limit }
        guard String(data: bytes, encoding: .utf8) != nil,
              let root = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { throw PublishedGarmentFailure.malformed }
        try PublishedGarmentPackage.exact(root, keys: rootKeys)
        guard root["format"] as? String == "onyou-discovery-publication",
              let schemaVersion = PublishedGarmentPackage.number(root["schemaVersion"]), schemaVersion == 1 else {
            throw PublishedGarmentFailure.unsupportedVersion
        }
        guard let id = PublishedGarmentPackage.uuid(root["id"]),
              let revisionNumber = PublishedGarmentPackage.number(root["revision"]),
              let revision = Int(exactly: revisionNumber), (1...1_000_000).contains(revision),
              let statusText = root["status"] as? String,
              let status = DiscoveryPublicationStatus(rawValue: statusText),
              let updatedAt = root["updatedAt"] as? String, validISO8601(updatedAt) else { throw PublishedGarmentFailure.malformed }

        let listingObject = try PublishedGarmentPackage.object(root, "listing")
        try PublishedGarmentPackage.exact(listingObject, keys: listingKeys)
        guard let brandID = PublishedGarmentPackage.uuid(listingObject["brandID"]),
              let brandName = validatedText(listingObject["brandName"], maximum: 100, nonempty: true),
              let brandDescription = validatedText(listingObject["brandDescription"], maximum: maximumDescriptionLength, nonempty: false),
              let productID = PublishedGarmentPackage.uuid(listingObject["productID"]),
              let productName = validatedText(listingObject["productName"], maximum: 100, nonempty: true),
              let description = validatedText(listingObject["description"], maximum: maximumDescriptionLength, nonempty: false),
              let sizeID = PublishedGarmentPackage.uuid(listingObject["sizeID"]),
              let sizeLabel = validatedText(listingObject["sizeLabel"], maximum: 100, nonempty: true) else { throw PublishedGarmentFailure.malformed }
        let productURL: String?
        if listingObject["productURL"] is NSNull {
            productURL = nil
        } else if let url = listingObject["productURL"] as? String, validHTTPSURL(url) {
            productURL = url
        } else {
            throw PublishedGarmentFailure.malformed
        }
        let metadata = DiscoveryMetadata(brandID: brandID, brandName: brandName, brandDescription: brandDescription,
                                         productID: productID, productName: productName, description: description,
                                         productURL: productURL, sizeID: sizeID, sizeLabel: sizeLabel)
        let listing = DiscoveryListing(id: id, revision: revision, status: status, updatedAt: updatedAt, listing: metadata)

        let assetValue = root["asset"]
        if status == .withdrawn {
            guard assetValue is NSNull else { throw PublishedGarmentFailure.malformed }
            return ValidatedDiscoveryPublication(listing: listing, garment: nil,
                                                 assetSHA256: nil, envelopeSHA256: PublishedGarmentPackage.sha256(bytes),
                                                 envelopeByteLength: bytes.count)
        }

        let asset = try PublishedGarmentPackage.object(root, "asset")
        try PublishedGarmentPackage.exact(asset, keys: assetKeys)
        guard let fileName = asset["fileName"] as? String,
              validAssetFileName(fileName),
              let byteLengthNumber = PublishedGarmentPackage.number(asset["byteLength"]),
              let byteLength = Int(exactly: byteLengthNumber), byteLength > 0,
              byteLength <= PublishedGarmentPackage.maximumBytes,
              let digest = asset["sha256"] as? String, PublishedGarmentPackage.hash(digest),
              let dataString = asset["data"] as? String else { throw PublishedGarmentFailure.malformed }
        guard dataString.utf8.count <= PublishedGarmentPackage.maximumBytes else { throw PublishedGarmentFailure.limit }
        let assetBytes = Data(dataString.utf8)
        guard assetBytes.count == byteLength, PublishedGarmentPackage.sha256(assetBytes) == digest else { throw PublishedGarmentFailure.integrity }
        let garment = try PublishedGarmentPackage.decode(assetBytes, sourceName: fileName)
        guard matches(garment, metadata: metadata) else { throw PublishedGarmentFailure.integrity }
        return ValidatedDiscoveryPublication(listing: listing, garment: garment,
                                             assetSHA256: digest, envelopeSHA256: PublishedGarmentPackage.sha256(bytes),
                                             envelopeByteLength: bytes.count)
    }

    static func validMetadata(_ metadata: DiscoveryMetadata) -> Bool {
        validatedText(metadata.brandName, maximum: 100, nonempty: true) != nil &&
        validatedText(metadata.brandDescription, maximum: maximumDescriptionLength, nonempty: false) != nil &&
        validatedText(metadata.productName, maximum: 100, nonempty: true) != nil &&
        validatedText(metadata.description, maximum: maximumDescriptionLength, nonempty: false) != nil &&
        validatedText(metadata.sizeLabel, maximum: 100, nonempty: true) != nil &&
        (metadata.productURL == nil || metadata.productURL.map(validHTTPSURL) == true)
    }

    static func validStoredListing(_ listing: DiscoveryListing) -> Bool {
        (1...1_000_000).contains(listing.revision) && validISO8601(listing.updatedAt) && validMetadata(listing.listing)
    }

    static func matches(_ garment: PublishedGarment, metadata: DiscoveryMetadata) -> Bool {
        garment.brandID == metadata.brandID && garment.brandName == metadata.brandName &&
        garment.productID == metadata.productID && garment.productName == metadata.productName &&
        garment.sizeID == metadata.sizeID && garment.sizeLabel == metadata.sizeLabel
    }

    static func validAssetFileName(_ value: String) -> Bool {
        (15...100).contains(value.utf16.count) &&
        value.range(of: "^[A-Za-z0-9][A-Za-z0-9_-]*\\.onyougarment\\z", options: .regularExpression) != nil
    }

    private static func validatedText(_ value: Any?, maximum: Int, nonempty: Bool) -> String? {
        guard let value = value as? String else { return nil }
        let length = value.unicodeScalars.count
        guard (nonempty ? length >= 1 : true), length <= maximum,
              value == value.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.unicodeScalars.contains(where: { $0.value <= 0x1f || $0.value == 0x7f }) else { return nil }
        return value
    }

    private static func validHTTPSURL(_ value: String) -> Bool {
        guard value.utf16.count <= 2_048, value.hasPrefix("https://"),
              !value.unicodeScalars.contains(where: { $0.value <= 0x20 || $0.value == 0x7f }),
              let components = URLComponents(string: value), components.scheme == "https",
              let host = components.host, !host.isEmpty, components.user == nil, components.password == nil else { return false }
        return true
    }

    private static func validISO8601(_ value: String) -> Bool {
        guard value.range(of: #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$"#, options: .regularExpression) != nil else { return false }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if fractional.date(from: value) != nil { return true }
        let wholeSeconds = ISO8601DateFormatter()
        wholeSeconds.formatOptions = [.withInternetDateTime]
        return wholeSeconds.date(from: value) != nil
    }
}
