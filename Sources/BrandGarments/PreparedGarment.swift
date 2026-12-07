import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import simd

struct PreparedGarment {
    struct Source {
        let kind: String
        let label: String
        let sha256: String
        let tool: String
        let rights: String
    }

    let packageSHA256: String
    let referencePoseID: String
    let highShoulder: SIMD3<Double>
    let source: Source
    let materialName: String?
    let texture: PreparedGarmentTexture?
}

struct PreparedGarmentTexture {
    let sha256: String
    let image: CGImage
    let texcoords: [SIMD2<Float>]
}

extension PublishedGarmentPackage {
    static func decodePrepared(_ root: [String: Any], bytes: Data, sourceName: String) throws -> PublishedGarment {
        try exact(root, keys: ["format", "schemaVersion", "id", "brand", "product", "size", "coordinates", "geometry",
                              "referencePose", "anchors", "visualMaterial", "source", "preview"])
        let brand = try object(root, "brand")
        let product = try object(root, "product")
        let size = try object(root, "size")
        try exact(brand, keys: ["id", "name"])
        try exact(product, keys: ["id", "name", "garmentRevisionId", "category"])
        try exact(size, keys: ["id", "label", "specificationRevisionId"])
        guard let packageID = uuid(root["id"]), let brandID = uuid(brand["id"]), let brandName = safeName(brand["name"]),
              let productID = uuid(product["id"]), let productName = safeName(product["name"]), let revisionID = uuid(product["garmentRevisionId"]),
              let sizeID = uuid(size["id"]), let sizeLabel = safeName(size["label"]), let sizeRevision = uuid(size["specificationRevisionId"]),
              root["preview"] as? String == "visual-preview-v1" else { throw PublishedGarmentFailure.malformed }
        guard product["category"] as? String == "tee", root["referencePose"] as? String == referencePose else {
            throw PublishedGarmentFailure.incompatible
        }
        try validateCoordinates(object(root, "coordinates"))
        let anchors = try object(root, "anchors")
        try exact(anchors, keys: ["highShoulder"])
        guard let shoulder = anchors["highShoulder"] as? [Any], shoulder.count == 3,
              shoulder.allSatisfy({ number($0) == 0 }) else { throw PublishedGarmentFailure.incompatible }

        let origin = try object(root, "source")
        try exact(origin, keys: ["kind", "label", "sha256", "tool", "rights"])
        guard let kind = origin["kind"] as? String, ["licensed-pattern-fixture", "authorized-pattern"].contains(kind),
              let label = safeName(origin["label"]), let tool = safeName(origin["tool"]),
              let rights = safeText(origin["rights"], minimum: 1, maximum: 2_000),
              let sourceHash = origin["sha256"] as? String, hash(sourceHash) else { throw PublishedGarmentFailure.malformed }

        let material = try object(root, "visualMaterial")
        guard let rawTexture = material["texture"] else { throw PublishedGarmentFailure.texture }
        try exact(material, keys: ["color", "name", "texture"])
        let color = try materialColor(material["color"])
        let materialName = safeName(material["name"])
        guard materialName != nil || material["name"] is NSNull else { throw PublishedGarmentFailure.malformed }
        let textured = !(rawTexture is NSNull)
        let descriptor = try object(root, "geometry")
        guard (descriptor["format"] as? String == "onyou-mesh-uv-v1") == textured else { throw PublishedGarmentFailure.texture }
        let mesh = try packagedMesh(descriptor, textured: textured)
        let texture: PreparedGarmentTexture?
        if textured {
            guard let fields = rawTexture as? [String: Any], let texcoords = mesh.texcoords else { throw PublishedGarmentFailure.texture }
            texture = try decodeTexture(fields, texcoords: texcoords)
        } else {
            texture = nil
        }
        let reference = try authoredReference()
        let prepared = PreparedGarment(packageSHA256: sha256(bytes), referencePoseID: referencePose, highShoulder: .zero,
                                       source: .init(kind: kind, label: label, sha256: sourceHash, tool: tool, rights: rights),
                                       materialName: materialName, texture: texture)
        return PublishedGarment(
            publicationID: packageID, localID: UUID(), brandID: brandID, brandName: brandName,
            productID: productID, productName: productName, revisionID: revisionID, sizeID: sizeID,
            sizeLabel: sizeLabel, sizeSpecificationRevisionID: sizeRevision,
            sourceName: sourceName, packageBytes: bytes, geometryID: mesh.id, geometrySHA256: mesh.sha256,
            surfaceSHA256: mesh.surfaceSHA256, vertices: mesh.vertices, indices: mesh.indices,
            baseGarment: reference.shorts, color: color, reference: reference.body,
            referenceModelID: reference.target.id, referenceName: reference.name, referenceSourceSHA256: referenceSourceSHA256,
            bodySurfaceSHA256: reference.target.geometrySHA256, baseGarmentSurfaceSHA256: reference.shortsSHA256,
            previewTarget: reference.target, placement: reference.placement, prepared: prepared
        )
    }

    private static func decodeTexture(_ descriptor: [String: Any], texcoords: [SIMD2<Float>]) throws -> PreparedGarmentTexture {
        guard Set(descriptor.keys) == ["format", "byteLength", "sha256", "data"], descriptor["format"] as? String == "png",
              let length = integer(descriptor["byteLength"]), length > 0,
              let digest = descriptor["sha256"] as? String, hash(digest), let encoded = descriptor["data"] as? String else {
            throw PublishedGarmentFailure.texture
        }
        guard length <= 4 * 1_048_576 else { throw PublishedGarmentFailure.limit }
        guard encoded.utf8.count == ((length + 2) / 3) * 4, let payload = Data(base64Encoded: encoded), payload.count == length,
              payload.base64EncodedString() == encoded else { throw PublishedGarmentFailure.texture }
        guard sha256(payload) == digest else { throw PublishedGarmentFailure.integrity }
        let dimensions = try pngDimensions(payload)
        // Do not retain a decoded bitmap per saved publication. SceneKit
        // requests the pixels of this bounded image only when presenting it.
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(payload as CFData, options),
              CGImageSourceGetType(source) == UTType.png.identifier as CFString,
              CGImageSourceGetCount(source) == 1, CGImageSourceGetStatus(source) == .statusComplete,
              let image = CGImageSourceCreateImageAtIndex(source, 0, options),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
              image.width == dimensions.width, image.height == dimensions.height, image.bitsPerComponent == 8 else {
            throw PublishedGarmentFailure.texture
        }
        return PreparedGarmentTexture(sha256: digest, image: image, texcoords: texcoords)
    }

    private static let pngCRC: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index)) { crc, _ in (crc >> 1) ^ (crc & 1 == 0 ? 0 : 0xedb8_8320) }
    }

    // The preview accepts direct-color PNG with no metadata or animation chunks.
    // Decide dimensions and verify chunk integrity before handing bytes to ImageIO.
    private static func pngDimensions(_ payload: Data) throws -> (width: Int, height: Int) {
        try payload.withUnsafeBytes { bytes in
            func be32(_ at: Int) -> UInt32 {
                (UInt32(bytes[at]) << 24) | (UInt32(bytes[at + 1]) << 16) | (UInt32(bytes[at + 2]) << 8) | UInt32(bytes[at + 3])
            }
            guard bytes.count >= 45, be32(0) == 0x8950_4e47, be32(4) == 0x0d0a_1a0a,
                  be32(8) == 13, be32(12) == 0x4948_4452,
                  bytes[24] == 8, bytes[25] == 2 || bytes[25] == 6,
                  bytes[26] == 0, bytes[27] == 0, bytes[28] == 0 else { throw PublishedGarmentFailure.texture }
            let width = Int(be32(16)), height = Int(be32(20))
            guard width > 0, height > 0, width <= 2048, height <= 2048 else { throw PublishedGarmentFailure.limit }
            var offset = 8
            var compressed = 0
            while bytes.count - offset >= 12 {
                let size = Int(be32(offset))
                guard size <= bytes.count - offset - 12 else { throw PublishedGarmentFailure.texture }
                let end = offset + 8 + size
                let type = be32(offset + 4)
                switch type {
                case 0x4948_4452 where offset == 8: break // IHDR
                case 0x4944_4154: compressed += size // IDAT
                case 0x4945_4e44 where size == 0 && compressed > 0 && end + 4 == bytes.count: break // IEND
                default: throw PublishedGarmentFailure.texture
                }
                var crc: UInt32 = .max
                for i in (offset + 4)..<end {
                    crc = (crc >> 8) ^ pngCRC[Int((crc ^ UInt32(bytes[i])) & 0xff)]
                }
                guard ~crc == be32(end) else { throw PublishedGarmentFailure.texture }
                if type == 0x4945_4e44 { return (width, height) }
                offset = end + 4
            }
            throw PublishedGarmentFailure.texture
        }
    }
}
