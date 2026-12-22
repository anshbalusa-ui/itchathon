import CoreFoundation
import CryptoKit
import Foundation
import Observation
import UIKit
import simd
struct PublishedGarment: Identifiable, Sendable {
    let publicationID: UUID
    let localID: UUID
    let brandID: UUID
    let brandName: String
    let productID: UUID
    let productName: String
    let revisionID: UUID
    let sizeID: UUID
    let sizeLabel: String
    let sizeSpecificationRevisionID: UUID
    let sourceName: String
    let packageBytes: Data
    let geometryID: UUID
    let geometrySHA256: String
    let surfaceSHA256: String
    let vertices: [RendererVertex]
    let indices: [UInt32]
    let baseGarment: RendererMesh
    let color: UIColor
    let reference: RendererMesh
    let referenceModelID: UUID
    let referenceName: String
    let referenceSourceSHA256: String
    let bodySurfaceSHA256: String
    let baseGarmentSurfaceSHA256: String
    let previewTarget: PublishedPreviewTarget
    let placement: RigidGarmentPlacement
    let prepared: PreparedGarment?

    var translation: SIMD3<Float> { placement.translation }

    func placement(for target: PublishedPreviewTarget) -> PublishedPreviewTarget.Admission {
        guard prepared != nil else { return .unavailable([.unsupportedGarment]) }
        return target.admit(.tee)
    }

    func placement(for asset: AvatarScanAsset, registration: PublishedPreviewTarget.PersonalRegistration?) -> PublishedPreviewTarget.Admission {
        guard prepared != nil else { return .unavailable([.unsupportedGarment]) }
        return PublishedPreviewTarget.admit(asset, registration: registration)
    }
    var id: UUID { localID }
    var sourceSize: String { "\(sourceName) · \(ByteCountFormatter.string(fromByteCount: Int64(packageBytes.count), countStyle: .file))" }
}

enum PublishedGarmentFailure: Error, LocalizedError {
    case malformed, limit, integrity, incompatible, conflict, stale, identityChanged, unsupportedVersion, texture
    var errorDescription: String? {
        switch self {
        case .malformed: "This garment package is malformed or uses unsupported fields."
        case .limit: "This garment package is larger than the supported limit."
        case .integrity: "This garment package failed its integrity checks."
        case .incompatible: "This garment package uses an unsupported reference model or coordinate system."
        case .conflict: "This publication already exists with different package bytes."
        case .stale: "This discovery publication is older than the saved listing."
        case .identityChanged: "This discovery revision changed its brand, product or size identity."
        case .unsupportedVersion: "This garment package version is not supported. Export a version this app can open."
        case .texture: "The garment texture is missing, damaged or unsupported. Export a single RGB or RGBA PNG, up to 2048 × 2048."
        }
    }
}

enum PublishedGarmentPackage {
    static let maximumBytes = 8 * 1_048_576
    private static let maxGeometry = 3 * 1_048_576
    private static let keys: [String: Set<String>] = [
        "root": ["format","schemaVersion","id","createdAt","producer","brand","product","size","approval","coordinates","geometry","reference","garmentToReference","visualMaterial","preview","templateSource"],
        "producer": ["name","version"], "brand": ["id","name"], "product": ["id","name","garmentRevisionId"],
        "size": ["id","label","specificationRevisionId"], "approval": ["approved","approvedAt","rights","notice"],
        "coordinates": ["units","handedness","up","front","winding","matrixOrder","frameId","garmentOrigin"],
        "geometry": ["id","format","byteLength","sha256","surfaceSha256","vertexCount","indexCount","data"],
        "reference": ["modelRevisionId","name","poseId","heightM","sourceSha256","bodySurfaceSha256","baseGarmentSurfaceSha256"],
        "visualMaterial": ["color"], "preview": ["kind","adapter","limitations"],
        "templateSource": ["id","version","sha256","license","notice"]
    ]

    static func decode(_ bytes: Data, sourceName: String) throws -> PublishedGarment {
        guard bytes.count <= maximumBytes else { throw PublishedGarmentFailure.limit }
        guard safeName(sourceName) != nil, String(data: bytes, encoding: .utf8) != nil,
              let root = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              root["format"] as? String == "onyou-published-garment",
              let version = number(root["schemaVersion"]), version.rounded() == version else { throw PublishedGarmentFailure.malformed }
        switch version {
        case 1: return try decodeLegacy(root, bytes: bytes, sourceName: sourceName)
        case 2: return try decodePrepared(root, bytes: bytes, sourceName: sourceName)
        default: throw PublishedGarmentFailure.unsupportedVersion
        }
    }

    private static func decodeLegacy(_ root: [String: Any], bytes: Data, sourceName: String) throws -> PublishedGarment {
        try exact(root, "root")
        guard let publication = uuid(root["id"]), let createdAt = iso(root["createdAt"] as? String) else { throw PublishedGarmentFailure.malformed }
        let producer = try object(root, "producer"); try exact(producer, "producer")
        guard producer["name"] as? String == "On You Studio", producer["version"] as? String == "0.1.0" else { throw PublishedGarmentFailure.malformed }
        let brand = try object(root, "brand"); try exact(brand, "brand")
        let product = try object(root, "product"); try exact(product, "product")
        let size = try object(root, "size"); try exact(size, "size")
        guard uuid(brand["id"]) != nil, uuid(product["id"]) != nil, uuid(product["garmentRevisionId"]) != nil,
              uuid(size["id"]) != nil, uuid(size["specificationRevisionId"]) != nil,
              let brandName = safeName(brand["name"]), let productName = safeName(product["name"]),
              let sizeLabel = safeName(size["label"]) else { throw PublishedGarmentFailure.malformed }
        let approval = try object(root, "approval"); try exact(approval, "approval")
        guard boolean(approval["approved"]), let approvedAt = iso(approval["approvedAt"] as? String), approvedAt <= createdAt,
              approval["rights"] as? String == "publisher-declared-local-preview",
              safeText(approval["notice"], minimum: 20, maximum: 2_000) != nil else { throw PublishedGarmentFailure.malformed }
        try validateCoordinates(object(root, "coordinates"))
        let mesh = try packagedMesh(object(root, "geometry"), textured: false)
        let model = try object(root, "reference"); try exact(model, "reference")
        guard let modelID = model["modelRevisionId"] as? String,
              modelID == modelAID || modelID == modelBID else { throw PublishedGarmentFailure.incompatible }
        let reference = try authoredReference(variantB: modelID == modelBID)
        let height = reference.height
        guard model["name"] as? String == reference.name, model["poseId"] as? String == referencePose,
              number(model["heightM"]) == height, model["sourceSha256"] as? String == referenceSourceSHA256,
              model["bodySurfaceSha256"] as? String == reference.target.geometrySHA256,
              model["baseGarmentSurfaceSha256"] as? String == reference.shortsSHA256 else { throw PublishedGarmentFailure.incompatible }
        guard let transform = root["garmentToReference"] as? [Any],
              transform.allSatisfy({ number($0) != nil }) else { throw PublishedGarmentFailure.incompatible }
        let anchorY = height * 1.5 / 1.8
        let expectedTransform: [Double] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, anchorY, 0.055, 1]
        guard transform.compactMap(number) == expectedTransform else { throw PublishedGarmentFailure.incompatible }
        let material = try object(root, "visualMaterial"); try exact(material, "visualMaterial")
        let color = try materialColor(material["color"])
        let preview = try object(root, "preview"); try exact(preview, "preview")
        let requiredLimitations: Set<String> = [
            "Illustrative geometry; not cloth simulation or a fit prediction.",
            "Only the bundled authored reference pose is supported; personal-scan placement is unavailable.",
            "Body intersections may occur. No sizing recommendation or production validation.",
            "Rights are declared by the publisher, not independently verified."
        ]
        guard preview["kind"] as? String == "illustrative", preview["adapter"] as? String == "parametric-preview-v1",
              let limitations = preview["limitations"] as? [String], limitations.count == 4,
              Set(limitations) == requiredLimitations else { throw PublishedGarmentFailure.malformed }
        let source = try object(root, "templateSource"); try exact(source, "templateSource")
        guard source["id"] as? String == "8f014f10-1f76-4af7-a327-b2316f9c2f1a", source["version"] as? String == "2.0.0",
              source["sha256"] as? String == "4b323199f17e513bec2015b73ed4086f5a033b5255facf09717fa9bdf7930203",
              source["license"] as? String == "CC0-1.0",
              safeText(source["notice"], minimum: 20, maximum: 2_000) != nil else { throw PublishedGarmentFailure.malformed }
        return PublishedGarment(
            publicationID: publication, localID: UUID(), brandID: uuid(brand["id"])!, brandName: brandName,
            productID: uuid(product["id"])!, productName: productName, revisionID: uuid(product["garmentRevisionId"])!,
            sizeID: uuid(size["id"])!, sizeLabel: sizeLabel, sizeSpecificationRevisionID: uuid(size["specificationRevisionId"])!,
            sourceName: sourceName, packageBytes: bytes, geometryID: mesh.id,
            geometrySHA256: mesh.sha256, surfaceSHA256: mesh.surfaceSHA256,
            vertices: mesh.vertices, indices: mesh.indices, baseGarment: reference.shorts, color: color, reference: reference.body,
            referenceModelID: reference.target.id, referenceName: reference.name,
            referenceSourceSHA256: referenceSourceSHA256,
            bodySurfaceSHA256: reference.target.geometrySHA256, baseGarmentSurfaceSHA256: reference.shortsSHA256,
            previewTarget: reference.target, placement: reference.placement, prepared: nil
        )
    }

    struct PackagedMesh {
        let id: UUID
        let sha256: String
        let surfaceSHA256: String
        let vertices: [RendererVertex]
        let indices: [UInt32]
        let texcoords: [SIMD2<Float>]?
    }

    static func packagedMesh(_ descriptor: [String: Any], textured: Bool) throws -> PackagedMesh {
        try exact(descriptor, "geometry")
        guard let id = uuid(descriptor["id"]), descriptor["format"] as? String == meshFormat(textured),
              let text = descriptor["data"] as? String,
              let vertexCount = integer(descriptor["vertexCount"]), let indexCount = integer(descriptor["indexCount"]),
              let length = integer(descriptor["byteLength"]) else { throw PublishedGarmentFailure.malformed }
        guard length <= maxGeometry, text.utf8.count <= maxGeometry else { throw PublishedGarmentFailure.limit }
        let bytes = Data(text.utf8)
        guard length == bytes.count, let digest = descriptor["sha256"] as? String, sha256(bytes) == digest,
              let surface = descriptor["surfaceSha256"] as? String, hash(surface) else { throw PublishedGarmentFailure.integrity }
        let mesh = try decodeMesh(bytes, vertexCount: vertexCount, indexCount: indexCount, textured: textured)
        guard surfaceHash(vertices: mesh.vertices, indices: mesh.indices) == surface else { throw PublishedGarmentFailure.integrity }
        return PackagedMesh(id: id, sha256: digest, surfaceSHA256: surface, vertices: mesh.vertices,
                            indices: mesh.indices, texcoords: mesh.texcoords)
    }

    private static func meshFormat(_ textured: Bool) -> String { textured ? "onyou-mesh-uv-v1" : "onyou-mesh-v1" }

    private static func decodeMesh(_ data: Data, vertexCount: Int, indexCount: Int, textured: Bool = false) throws
        -> (vertices: [RendererVertex], indices: [UInt32], texcoords: [SIMD2<Float>]?) {
        let keys: Set<String> = textured ? ["format", "positions", "normals", "indices", "texcoords"] : ["format", "positions", "normals", "indices"]
        guard vertexCount <= 50_000, indexCount <= 300_000 else { throw PublishedGarmentFailure.limit }
        guard vertexCount >= 3, indexCount >= 3, indexCount % 3 == 0,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any], Set(object.keys) == keys,
              object["format"] as? String == meshFormat(textured),
              let positions = object["positions"] as? [Any], positions.count == vertexCount * 3,
              let normals = object["normals"] as? [Any], normals.count == vertexCount * 3,
              let rawIndices = object["indices"] as? [Any], rawIndices.count == indexCount else { throw PublishedGarmentFailure.malformed }
        var vertices: [RendererVertex] = []
        vertices.reserveCapacity(vertexCount)
        var minimum = SIMD3<Double>(repeating: .infinity)
        var maximum = SIMD3<Double>(repeating: -.infinity)
        for i in 0..<vertexCount {
            guard let px = number(positions[i * 3]), let py = number(positions[i * 3 + 1]), let pz = number(positions[i * 3 + 2]),
                  let nx = number(normals[i * 3]), let ny = number(normals[i * 3 + 1]), let nz = number(normals[i * 3 + 2]) else { throw PublishedGarmentFailure.malformed }
            let p = SIMD3(Float(px), Float(py), Float(pz))
            let n = SIMD3(Float(nx), Float(ny), Float(nz))
            guard abs(px) <= 10, abs(py) <= 10, abs(pz) <= 10,
                  p.x.isFinite, p.y.isFinite, p.z.isFinite,
                  n.x.isFinite, n.y.isFinite, n.z.isFinite,
                  abs(sqrt(nx * nx + ny * ny + nz * nz) - 1) <= 0.02 else { throw PublishedGarmentFailure.malformed }
            minimum = simd_min(minimum, SIMD3(px, py, pz))
            maximum = simd_max(maximum, SIMD3(px, py, pz))
            vertices.append(RendererVertex(position: p, normal: n))
        }
        guard max(maximum.x - minimum.x, max(maximum.y - minimum.y, maximum.z - minimum.z)) <= 3 else { throw PublishedGarmentFailure.malformed }
        var indices: [UInt32] = []
        indices.reserveCapacity(indexCount)
        for raw in rawIndices {
            guard let value = integer(raw), value < vertexCount else { throw PublishedGarmentFailure.malformed }
            indices.append(UInt32(value))
        }
        var used = [UInt8](repeating: 0, count: vertexCount)
        var edges: [Int: UInt8] = [:]
        edges.reserveCapacity(indexCount)
        for offset in stride(from: 0, to: indices.count, by: 3) {
            let a = indices[offset], b = indices[offset + 1], c = indices[offset + 2]
            guard a != b, b != c, c != a else { throw PublishedGarmentFailure.malformed }
            used[Int(a)] = 1; used[Int(b)] = 1; used[Int(c)] = 1
            let pa = vertices[Int(a)].position, pb = vertices[Int(b)].position, pc = vertices[Int(c)].position
            let ux = Double(pb.x) - Double(pa.x), uy = Double(pb.y) - Double(pa.y), uz = Double(pb.z) - Double(pa.z)
            let vx = Double(pc.x) - Double(pa.x), vy = Double(pc.y) - Double(pa.y), vz = Double(pc.z) - Double(pa.z)
            let crossX = uy * vz - uz * vy, crossY = uz * vx - ux * vz, crossZ = ux * vy - uy * vx
            guard sqrt(crossX * crossX + crossY * crossY + crossZ * crossZ) >= 1e-12 else { throw PublishedGarmentFailure.malformed }
            for side in 0..<3 {
                let first: UInt32
                let second: UInt32
                switch side {
                case 0: first = a; second = b
                case 1: first = b; second = c
                default: first = c; second = a
                }
                let low = min(first, second), high = max(first, second)
                let edge = Int(low) * vertexCount + Int(high)
                let direction: UInt8 = first < second ? 1 : 2
                let previous = edges[edge] ?? 0
                guard previous != 3, previous & direction == 0 else { throw PublishedGarmentFailure.malformed }
                edges[edge] = previous | direction
            }
        }
        guard !used.contains(0) else { throw PublishedGarmentFailure.malformed }
        guard textured else { return (vertices, indices, nil) }
        guard let rawUVs = object["texcoords"] as? [Any], rawUVs.count == vertexCount * 2 else { throw PublishedGarmentFailure.texture }
        var uvs: [SIMD2<Float>] = []
        uvs.reserveCapacity(vertexCount)
        for i in stride(from: 0, to: rawUVs.count, by: 2) {
            guard let u = number(rawUVs[i]), let v = number(rawUVs[i + 1]),
                  (0...1).contains(u), (0...1).contains(v) else { throw PublishedGarmentFailure.texture }
            uvs.append(SIMD2(Float(u), Float(v)))
        }
        return (vertices, indices, uvs)
    }

    struct AuthoredReference {
        let body: RendererMesh
        let shorts: RendererMesh
        let shortsSHA256: String
        let name: String
        let height: Double
        let target: PublishedPreviewTarget
        let placement: RigidGarmentPlacement
    }

    private static let modelAID = "2c2b9358-8c8c-5146-829e-6d9415e86969"
    private static let modelBID = "b2f0c62c-9938-57ca-bc81-582fb12ba8ff"
    static let referencePose = "authored-standing-v1"
    static let referenceSourceSHA256 = "6977bd1aeba54c9f4ef82f9d7f9b8b996d030b2758e226b61dcb9fbccfe4f6e9"
    private static let modelA = Result { try loadAuthoredReference(variantB: false) }
    private static let modelB = Result { try loadAuthoredReference(variantB: true) }

    static func authoredReference(variantB: Bool = false) throws -> AuthoredReference {
        try (variantB ? modelB : modelA).get()
    }

    private static func loadAuthoredReference(variantB: Bool) throws -> AuthoredReference {
        let assets = try HumanShowcaseAssets.load()
        let body = referenceMesh(assets.body, variantB: variantB)
        let shorts = referenceMesh(assets.shorts, variantB: variantB)
        let height = variantB ? 1.71 : 1.8
        let target = PublishedPreviewTarget(
            id: UUID(uuidString: variantB ? modelBID : modelAID)!, geometrySHA256: surfaceHash(body),
            source: .authoredReference, integrity: .admittedIndexedSurface, unit: .meters,
            scale: .authoredMeters, pose: .authoredStanding, region: .upperTorso,
            registration: .init(frameID: "onyou-y-up-m", provenance: "Pinned authored pose and preview datum",
                                right: SIMD3(1, 0, 0), up: SIMD3(0, 1, 0), front: SIMD3(0, 0, 1),
                                highShoulder: SIMD3(0, height * 1.5 / 1.8, 0.055)),
            bounds: .init(minimum: SIMD3<Double>(body.minimum), maximum: SIMD3<Double>(body.maximum))
        )
        guard case .authoredReference(let placement) = target.admit(.tee) else { throw PublishedGarmentFailure.incompatible }
        return AuthoredReference(body: body, shorts: shorts, shortsSHA256: surfaceHash(shorts),
                                 name: variantB ? "Fit Model B" : "Fit Model A", height: height, target: target, placement: placement)
    }

    private static func referenceMesh(_ source: RendererMesh, variantB: Bool) -> RendererMesh {
        guard variantB else { return source }
        var vertices: [RendererVertex] = []
        vertices.reserveCapacity(source.vertices.count)
        var minimum = SIMD3<Float>(repeating: .infinity)
        var maximum = SIMD3<Float>(repeating: -.infinity)
        for vertex in source.vertices {
            let p = vertex.position
            let adjusted = SIMD3(Float(Double(p.x) * 1.12), Float(Double(p.y) * 0.95), Float((Double(p.z) - 0.055) * 1.08 + 0.055))
            let nx = Double(vertex.normal.x) / 1.12
            let ny = Double(vertex.normal.y) / 0.95
            let nz = Double(vertex.normal.z) / 1.08
            let normalLength = sqrt(nx * nx + ny * ny + nz * nz)
            let normal = SIMD3(Float(nx / normalLength), Float(ny / normalLength), Float(nz / normalLength))
            vertices.append(RendererVertex(position: adjusted, normal: normal))
            minimum = simd_min(minimum, adjusted)
            maximum = simd_max(maximum, adjusted)
        }
        return RendererMesh(vertices: vertices, indices: source.indices, minimum: minimum, maximum: maximum)
    }
    private static func surfaceHash(_ mesh: RendererMesh) -> String {
        surfaceHash(vertices: mesh.vertices, indices: mesh.indices)
    }
    private static func surfaceHash<Index: BinaryInteger>(vertices: [RendererVertex], indices: [Index]) -> String {
        hex(SHA256.hash(data: surfaceBytes(vertices: vertices, indices: indices)))
    }
    static func sha256(_ bytes: Data) -> String { hex(SHA256.hash(data: bytes)) }
    private static let hexDigits = Array("0123456789abcdef")
    private static func hex(_ digest: SHA256.Digest) -> String {
        var value = ""
        value.reserveCapacity(64)
        for byte in digest {
            value.append(hexDigits[Int(byte >> 4)])
            value.append(hexDigits[Int(byte & 0x0f)])
        }
        return value
    }
    private static func surfaceBytes<VertexSequence: Collection, IndexSequence: Collection>(
        vertices: VertexSequence, indices: IndexSequence
    ) -> Data where VertexSequence.Element == RendererVertex, IndexSequence.Element: BinaryInteger {
        var data = Data()
        data.reserveCapacity(25 + vertices.count * 12 + indices.count * 4)
        data.append(contentsOf: "onyou-surface-v1\0".utf8)
        append(UInt32(vertices.count), to: &data)
        append(UInt32(indices.count), to: &data)
        for vertex in vertices {
            let p = vertex.position
            append(p.x == 0 ? 0 : p.x.bitPattern, to: &data)
            append(p.y == 0 ? 0 : p.y.bitPattern, to: &data)
            append(p.z == 0 ? 0 : p.z.bitPattern, to: &data)
        }
        for index in indices { append(UInt32(index), to: &data) }
        return data
    }
    static func verifySurfaceHashFixture(_ fixtureBytes: Data) throws {
        guard fixtureBytes.count <= 1_000_000,
              let fixture = try JSONSerialization.jsonObject(with: fixtureBytes) as? [String: Any],
              Set(fixture.keys) == ["algorithm", "mesh", "surfaceSha256", "bytesHex"],
              fixture["algorithm"] as? String == "onyou-surface-v1",
              let meshObject = fixture["mesh"] as? [String: Any],
              let positions = meshObject["positions"] as? [Any], positions.count % 3 == 0,
              let indices = meshObject["indices"] as? [Any],
              let meshData = try? JSONSerialization.data(withJSONObject: meshObject),
              let mesh = try? decodeMesh(meshData, vertexCount: positions.count / 3, indexCount: indices.count),
              let digest = fixture["surfaceSha256"] as? String, hash(digest),
              let bytesHex = fixture["bytesHex"] as? String, bytesHex.range(of: "^(?:[0-9a-f]{2})+$", options: .regularExpression) != nil else { throw PublishedGarmentFailure.malformed }
        let canonical = surfaceBytes(vertices: mesh.vertices, indices: mesh.indices)
        let calculatedHash = hex(SHA256.hash(data: canonical))
        var calculatedBytes = String()
        calculatedBytes.reserveCapacity(canonical.count * 2)
        for byte in canonical { calculatedBytes += String(format: "%02x", byte) }
        guard calculatedHash == digest, calculatedBytes == bytesHex else { throw PublishedGarmentFailure.integrity }
    }
    private static func append(_ value: UInt32, to data: inout Data) { var little = value.littleEndian; withUnsafeBytes(of: &little) { data.append(contentsOf: $0) } }
    private static func exact(_ object: [String: Any], _ name: String) throws { guard Set(object.keys) == keys[name] else { throw PublishedGarmentFailure.malformed } }
    static func exact(_ object: [String: Any], keys: Set<String>) throws {
        guard Set(object.keys) == keys else { throw PublishedGarmentFailure.malformed }
    }
    static func object(_ root: [String: Any], _ key: String) throws -> [String: Any] {
        guard let value = root[key] as? [String: Any] else { throw PublishedGarmentFailure.malformed }
        return value
    }
    static func integer(_ value: Any?) -> Int? {
        guard let n = number(value), n >= 0 else { return nil }
        return Int(exactly: n)
    }
    static func number(_ value: Any?) -> Double? { guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }; return n.doubleValue }
    static func uuid(_ value: Any?) -> UUID? {
        guard let s = value as? String, let id = UUID(uuidString: s), id.uuidString.lowercased() == s.lowercased() else { return nil }
        let parts = s.lowercased().split(separator: "-")
        guard parts.count == 5, ["1","2","3","4","5"].contains(String(parts[2].first ?? "0")),
              "89ab".contains(parts[3].first ?? "0") else { return nil }
        return id
    }
    static func hash(_ value: String) -> Bool { value.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil }
    static func safeName(_ value: Any?) -> String? { safeText(value, minimum: 1, maximum: 100) }
    static func safeText(_ value: Any?, minimum: Int, maximum: Int) -> String? {
        guard let s = value as? String, s.utf16.count >= minimum, s.utf16.count <= maximum,
              s == s.trimmingCharacters(in: .whitespacesAndNewlines),
              !s.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return nil }
        return s
    }
    private static func boolean(_ value: Any?) -> Bool {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return false }
        return number.boolValue
    }
    private static func iso(_ value: String?) -> Date? {
        guard let value, value.range(of: #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z$"#, options: .regularExpression) != nil else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) { return date }
        let wholeSeconds = ISO8601DateFormatter()
        wholeSeconds.formatOptions = [.withInternetDateTime]
        return wholeSeconds.date(from: value)
    }
    static func materialColor(_ value: Any?) throws -> UIColor {
        guard let hex = value as? String, hex.range(of: "^#[0-9a-f]{6}$", options: .regularExpression) != nil,
              let v = UInt32(hex.dropFirst(), radix: 16) else { throw PublishedGarmentFailure.malformed }
        return UIColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    static func validateCoordinates(_ value: [String: Any]) throws {
        try exact(value, "coordinates")
        guard value["units"] as? String == "m", value["handedness"] as? String == "right",
              value["up"] as? String == "+Y", value["front"] as? String == "+Z",
              value["winding"] as? String == "counter-clockwise", value["matrixOrder"] as? String == "column-major",
              value["frameId"] as? String == "onyou-y-up-m", value["garmentOrigin"] as? String == "high-shoulder" else {
            throw PublishedGarmentFailure.incompatible
        }
    }
}

@MainActor
@Observable
final class BrandGarmentStore {
    private(set) var garments: [PublishedGarment] = []
    private(set) var discoveryListings: [DiscoveryListing] = []
    private(set) var savedDiscoveryIDs: Set<UUID> = []
    private(set) var isImporting = false
    var error: String?
    private let root: URL
    private let indexURL: URL
    private let discoveryIndexURL: URL
    private let discoveryAssetsURL: URL
    private var persistedDiscoveryEntries: [DiscoveryIndexEntry] = []
    @ObservationIgnored private var discoveryIndexReadable = false
    private static let maximumPackages = 100
    private static let maximumPackageBytes = PublishedGarmentPackage.maximumBytes
    private static let maximumStoredBytes = 64 * 1_048_576
    private static let maximumIndexBytes = 64 * 1_024
    init(root: URL? = nil) {
        let base = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OnYouBrandGarments", isDirectory: true)
        self.root = base
        self.indexURL = base.appendingPathComponent("index.plist")
        self.discoveryIndexURL = base.appendingPathComponent("discovery-index.plist")
        self.discoveryAssetsURL = base.appendingPathComponent("discovery-assets", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: base.path)
            var values = URLResourceValues(); values.isExcludedFromBackup = true; var mutable = base; try mutable.setResourceValues(values)
            try reopen()
        } catch { self.error = "Saved brand garments could not be opened safely." }
        do { try loadDiscoveryIndex() }
        catch { self.error = "Saved discovery listings could not be opened safely." }
    }

    func discoveryAssetID(for listingID: UUID) -> UUID? {
        persistedDiscoveryEntries.first(where: { $0.listing.id == listingID })?.asset?.fileID
    }

    /// Load only the visible listing, never the collection's decoded meshes or textures.
    func discoveryGarment(for listing: DiscoveryListing) async throws -> PublishedGarment? {
        guard let asset = persistedDiscoveryEntries.first(where: { $0.listing == listing })?.asset else { return nil }
        let url = discoveryAssetsURL.appendingPathComponent(asset.fileName)
        let load = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let bytes = try Self.readVerifiedDiscoveryAsset(asset, at: url)
            try Task.checkCancellation()
            let garment = try PublishedGarmentPackage.decode(bytes, sourceName: asset.sourceName)
            guard garment.publicationID == asset.publicationID,
                  DiscoveryPublication.matches(garment, metadata: listing.listing) else { throw PublishedGarmentFailure.integrity }
            return garment
        }
        return try await withTaskCancellationHandler {
            let garment = try await load.value
            try Task.checkCancellation()
            return garment
        } onCancel: { load.cancel() }
    }

    func setDiscoverySaved(_ id: UUID, saved: Bool) {
        do {
            guard discoveryIndexReadable,
                  persistedDiscoveryEntries.contains(where: { $0.listing.id == id }) else { throw PublishedGarmentFailure.malformed }
            var updated = savedDiscoveryIDs
            if saved { updated.insert(id) } else { updated.remove(id) }
            guard updated != savedDiscoveryIDs else { error = nil; return }
            try saveDiscoveryIndex(persistedDiscoveryEntries, savedIDs: updated)
            savedDiscoveryIDs = updated
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    func importPackage(at url: URL) async {
        guard !isImporting else { return }
        isImporting = true
        error = nil
        defer { isImporting = false }
        do {
            let payload = try await Task.detached(priority: .userInitiated) {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let fileExtension = url.pathExtension.lowercased()
                let bytes = try Self.readBounded(at: url, maximumBytes: fileExtension == "onyougarment" ?
                                                PublishedGarmentPackage.maximumBytes : DiscoveryPublication.maximumEnvelopeBytes)
                if fileExtension == "onyoudiscovery" || (fileExtension != "onyougarment" && DiscoveryPublication.isEnvelope(bytes)) {
                    return ImportPayload.discovery(try DiscoveryPublication.decode(bytes))
                }
                let sourceName = String(url.lastPathComponent.prefix(100))
                return ImportPayload.garment(try PublishedGarmentPackage.decode(bytes, sourceName: sourceName))
            }.value
            try Task.checkCancellation()
            switch payload {
            case .garment(let garment): try importLegacyGarment(garment)
            case .discovery(let publication): try importDiscovery(publication)
            }
        } catch { self.error = error.localizedDescription }
    }

    private enum ImportPayload: Sendable {
        case garment(PublishedGarment)
        case discovery(ValidatedDiscoveryPublication)
    }

    private struct Entry: Codable { let localID: UUID; let publicationID: UUID; let filename: String; let sourceName: String }
    private struct DiscoveryIndex: Codable {
        let entries: [DiscoveryIndexEntry]
        let savedIDs: Set<UUID>
    }
    private struct DiscoveryIndexEntry: Codable {
        let listing: DiscoveryListing
        let asset: DiscoveryAsset?
        let envelopeByteLength: Int
        let envelopeSHA256: String
    }
    private struct DiscoveryAsset: Codable, Sendable {
        let publicationID: UUID
        let fileID: UUID
        let byteLength: Int
        let sha256: String
        let sourceName: String
        var fileName: String { fileID.uuidString + ".onyougarment" }
    }

    private func importLegacyGarment(_ garment: PublishedGarment) throws {
        let bytes = garment.packageBytes
        if let existing = garments.first(where: { $0.publicationID == garment.publicationID }) {
            guard existing.packageBytes == bytes else { throw PublishedGarmentFailure.conflict }
            error = nil
            return
        }
        var entries = try indexEntries()
        guard !entries.contains(where: { $0.publicationID == garment.publicationID }) else { throw PublishedGarmentFailure.conflict }
        let assets = persistedDiscoveryEntries.compactMap(\.asset)
        if let existing = assets.first(where: { $0.publicationID == garment.publicationID }) {
            guard existing.sha256 == PublishedGarmentPackage.sha256(bytes) else { throw PublishedGarmentFailure.conflict }
        }
        let storedBytes = try indexedPackageBytes(entries)
        guard discoveryIndexReadable,
              entries.count + assets.count < Self.maximumPackages,
              storedBytes + assets.reduce(0, { $0 + $1.byteLength }) <= Self.maximumStoredBytes - bytes.count else {
            throw PublishedGarmentFailure.limit
        }
        let destination = root.appendingPathComponent(garment.localID.uuidString + ".onyougarment")
        let staging = root.appendingPathComponent(UUID().uuidString + ".tmp")
        do {
            try bytes.write(to: staging, options: [.completeFileProtection])
            try FileManager.default.moveItem(at: staging, to: destination)
            guard try Self.readPackage(at: destination) == bytes else { throw PublishedGarmentFailure.integrity }
            entries.append(Entry(localID: garment.localID, publicationID: garment.publicationID,
                                 filename: destination.lastPathComponent, sourceName: garment.sourceName))
            try saveIndex(entries)
            garments.append(garment)
            error = nil
        } catch {
            try? FileManager.default.removeItem(at: staging)
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    nonisolated private static func readVerifiedDiscoveryAsset(_ asset: DiscoveryAsset, at url: URL) throws -> Data {
        let bytes = try readPackage(at: url)
        guard bytes.count == asset.byteLength, PublishedGarmentPackage.sha256(bytes) == asset.sha256 else {
            throw PublishedGarmentFailure.integrity
        }
        return bytes
    }

    nonisolated private static func readPackage(at url: URL) throws -> Data {
        try readBounded(at: url, maximumBytes: PublishedGarmentPackage.maximumBytes)
    }

    nonisolated private static func readBounded(at url: URL, maximumBytes: Int) throws -> Data {
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true else { throw PublishedGarmentFailure.malformed }
        guard let fileSize = values.fileSize, fileSize >= 0, fileSize <= maximumBytes else { throw PublishedGarmentFailure.limit }
        // Read a bounded snapshot even if a document provider changes the file
        // after the size check. Never map/copy its unbounded current contents.
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let bytes = try handle.read(upToCount: fileSize + 1) ?? Data()
        let trailing = try handle.read(upToCount: 1)
        guard bytes.count == fileSize, trailing?.isEmpty ?? true else { throw PublishedGarmentFailure.integrity }
        return bytes
    }

    private func importDiscovery(_ publication: ValidatedDiscoveryPublication) throws {
        guard discoveryIndexReadable else { throw PublishedGarmentFailure.integrity }
        let listing = publication.listing
        let oldIndex = persistedDiscoveryEntries.firstIndex(where: { $0.listing.id == listing.id })
        let oldEntry = oldIndex.map { persistedDiscoveryEntries[$0] }
        if let oldEntry {
            guard listing.revision >= oldEntry.listing.revision else { throw PublishedGarmentFailure.stale }
            if listing.revision == oldEntry.listing.revision {
                guard publication.envelopeByteLength == oldEntry.envelopeByteLength,
                      publication.envelopeSHA256 == oldEntry.envelopeSHA256 else { throw PublishedGarmentFailure.conflict }
                guard let asset = oldEntry.asset,
                      (try? Self.readVerifiedDiscoveryAsset(asset, at: discoveryAssetsURL.appendingPathComponent(asset.fileName))) == nil else { return }
                // An exact reimport can repair a missing/corrupt local copy without accepting changed bytes.
            }
            let previous = oldEntry.listing.listing
            guard listing.listing.brandID == previous.brandID, listing.listing.productID == previous.productID,
                  listing.listing.sizeID == previous.sizeID else { throw PublishedGarmentFailure.identityChanged }
        } else {
            guard persistedDiscoveryEntries.count < Self.maximumPackages else { throw PublishedGarmentFailure.limit }
        }

        let legacy = try indexEntries()
        let otherAssets = persistedDiscoveryEntries.enumerated().compactMap { $0.offset == oldIndex ? nil : $0.element.asset }
        let bytes = publication.garment?.packageBytes.count ?? 0
        let packageCount = legacy.count + otherAssets.count + (publication.garment == nil ? 0 : 1)
        let currentBytes = try indexedPackageBytes(legacy) + otherAssets.reduce(0) { $0 + $1.byteLength }
        guard packageCount <= Self.maximumPackages, currentBytes <= Self.maximumStoredBytes - bytes else {
            throw PublishedGarmentFailure.limit
        }

        var asset: DiscoveryAsset?
        var written: URL?
        do {
            if let garment = publication.garment, let digest = publication.assetSHA256 {
                if let oldAsset = oldEntry?.asset, oldAsset.publicationID == garment.publicationID,
                   oldAsset.sha256 != digest { throw PublishedGarmentFailure.conflict }
                if otherAssets.contains(where: { $0.publicationID == garment.publicationID && $0.sha256 != digest }) {
                    throw PublishedGarmentFailure.conflict
                }
                if let entry = legacy.first(where: { $0.publicationID == garment.publicationID }),
                   try Self.readPackage(at: root.appendingPathComponent(entry.filename)) != garment.packageBytes {
                    throw PublishedGarmentFailure.conflict
                }
                let next = DiscoveryAsset(publicationID: garment.publicationID, fileID: UUID(),
                                          byteLength: bytes, sha256: digest, sourceName: garment.sourceName)
                try FileManager.default.createDirectory(at: discoveryAssetsURL, withIntermediateDirectories: true)
                let url = discoveryAssetsURL.appendingPathComponent(next.fileName)
                try garment.packageBytes.write(to: url, options: [.atomic, .completeFileProtection])
                written = url
                _ = try Self.readVerifiedDiscoveryAsset(next, at: url)
                asset = next
            }
            let entry = DiscoveryIndexEntry(listing: listing, asset: asset, envelopeByteLength: publication.envelopeByteLength,
                                            envelopeSHA256: publication.envelopeSHA256)
            var updated = persistedDiscoveryEntries
            if let oldIndex { updated[oldIndex] = entry } else { updated.append(entry) }
            try saveDiscoveryIndex(updated, savedIDs: savedDiscoveryIDs)
            persistedDiscoveryEntries = updated
            discoveryListings = updated.map(\.listing)
            cleanDiscoveryOrphans(referenced: Set(updated.compactMap { $0.asset?.fileName }))
        } catch {
            if let written { try? FileManager.default.removeItem(at: written) }
            throw error
        }
    }

    private func saveDiscoveryIndex(_ entries: [DiscoveryIndexEntry], savedIDs: Set<UUID>) throws {
        let data = try PropertyListEncoder().encode(DiscoveryIndex(entries: entries, savedIDs: savedIDs))
        guard data.count <= Self.maximumIndexBytes else { throw PublishedGarmentFailure.limit }
        try data.write(to: discoveryIndexURL, options: [.atomic, .completeFileProtection])
    }

    private func loadDiscoveryIndex() throws {
        guard FileManager.default.fileExists(atPath: discoveryIndexURL.path) else {
            discoveryIndexReadable = true
            cleanDiscoveryOrphans(referenced: [])
            return
        }
        let data = try Self.readBounded(at: discoveryIndexURL, maximumBytes: Self.maximumIndexBytes)
        let index = try PropertyListDecoder().decode(DiscoveryIndex.self, from: data)
        let ids = Set(index.entries.map(\.listing.id))
        let assets = index.entries.compactMap(\.asset)
        guard index.entries.count <= Self.maximumPackages, ids.count == index.entries.count, index.savedIDs.isSubset(of: ids),
              Set(assets.map(\.fileID)).count == assets.count else { throw PublishedGarmentFailure.malformed }
        var storedBytes = 0
        for entry in index.entries {
            guard DiscoveryPublication.validStoredListing(entry.listing),
                  entry.envelopeByteLength > 0, entry.envelopeByteLength <= DiscoveryPublication.maximumEnvelopeBytes,
                  PublishedGarmentPackage.hash(entry.envelopeSHA256),
                  entry.listing.isWithdrawn == (entry.asset == nil) else { throw PublishedGarmentFailure.integrity }
            if let asset = entry.asset {
                guard asset.byteLength > 0, asset.byteLength <= Self.maximumPackageBytes,
                      storedBytes <= Self.maximumStoredBytes - asset.byteLength,
                      PublishedGarmentPackage.hash(asset.sha256),
                      DiscoveryPublication.validAssetFileName(asset.sourceName) else { throw PublishedGarmentFailure.integrity }
                storedBytes += asset.byteLength
            }
        }
        persistedDiscoveryEntries = index.entries
        discoveryListings = index.entries.map(\.listing)
        savedDiscoveryIDs = index.savedIDs
        discoveryIndexReadable = true
        cleanDiscoveryOrphans(referenced: Set(assets.map(\.fileName)))
    }

    private func cleanDiscoveryOrphans(referenced: Set<String>) {
        guard let files = try? FileManager.default.contentsOfDirectory(at: discoveryAssetsURL, includingPropertiesForKeys: nil) else { return }
        for file in files where !referenced.contains(file.lastPathComponent)
            && file.pathExtension == "onyougarment" && UUID(uuidString: file.deletingPathExtension().lastPathComponent) != nil {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func indexEntries() throws -> [Entry] {
        guard FileManager.default.fileExists(atPath: indexURL.path) else { return [] }
        guard let fileSize = try indexURL.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              fileSize >= 0, fileSize <= Self.maximumIndexBytes else { throw PublishedGarmentFailure.limit }
        let data = try Data(contentsOf: indexURL, options: .mappedIfSafe)
        guard data.count <= Self.maximumIndexBytes else { throw PublishedGarmentFailure.limit }
        let entries = try PropertyListDecoder().decode([Entry].self, from: data)
        guard entries.count <= Self.maximumPackages else { throw PublishedGarmentFailure.limit }
        return entries
    }
    private func indexedPackageBytes(_ entries: [Entry]) throws -> Int {
        var total = 0
        for entry in entries {
            guard entry.filename == entry.localID.uuidString + ".onyougarment" else { throw PublishedGarmentFailure.malformed }
            let url = root.appendingPathComponent(entry.filename)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            guard let fileSize = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  fileSize >= 0, fileSize <= Self.maximumPackageBytes,
                  total <= Self.maximumStoredBytes - fileSize else { throw PublishedGarmentFailure.limit }
            total += fileSize
        }
        return total
    }

    private func saveIndex(_ entries: [Entry]) throws {
        guard entries.count <= Self.maximumPackages else { throw PublishedGarmentFailure.limit }
        let data = try PropertyListEncoder().encode(entries)
        guard data.count <= Self.maximumIndexBytes else { throw PublishedGarmentFailure.limit }
        try data.write(to: indexURL, options: [.atomic, .completeFileProtection])
    }

    private func reopen() throws {
        var loaded: [PublishedGarment] = []
        var invalidEntryFound = false
        var storedBytes = 0
        let entries = try indexEntries()
        for entry in entries {
            do {
                guard entry.filename == entry.localID.uuidString + ".onyougarment" else { throw PublishedGarmentFailure.malformed }
                let url = root.appendingPathComponent(entry.filename)
                let packageBytes = try Self.readPackage(at: url)
                guard storedBytes <= Self.maximumStoredBytes - packageBytes.count else { throw PublishedGarmentFailure.limit }
                storedBytes += packageBytes.count
                guard entry.sourceName.utf16.count <= 100,
                      entry.sourceName == entry.sourceName.trimmingCharacters(in: .whitespacesAndNewlines),
                      !entry.sourceName.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { throw PublishedGarmentFailure.malformed }
                let decoded = try PublishedGarmentPackage.decode(packageBytes, sourceName: entry.sourceName)
                guard decoded.publicationID == entry.publicationID,
                      !loaded.contains(where: { $0.localID == entry.localID || $0.publicationID == entry.publicationID }) else { throw PublishedGarmentFailure.integrity }
                loaded.append(Self.withLocalID(decoded, entry.localID))
            } catch { invalidEntryFound = true }
        }
        cleanOrphans(referenced: Set(entries.map(\.filename)))
        garments = loaded
        if invalidEntryFound { error = "One or more saved brand packages failed verification and were not opened." }
    }

    private func cleanOrphans(referenced: Set<String>) {
        guard let files = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return }
        for file in files {
            let name = file.lastPathComponent
            if name.hasSuffix(".tmp") {
                try? FileManager.default.removeItem(at: file)
            } else if name.hasSuffix(".onyougarment"),
                      let id = UUID(uuidString: String(name.dropLast(".onyougarment".count))),
                      id.uuidString + ".onyougarment" == name, !referenced.contains(name) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    private static func withLocalID(_ garment: PublishedGarment, _ localID: UUID) -> PublishedGarment {
        PublishedGarment(
            publicationID: garment.publicationID, localID: localID, brandID: garment.brandID, brandName: garment.brandName,
            productID: garment.productID, productName: garment.productName, revisionID: garment.revisionID,
            sizeID: garment.sizeID, sizeLabel: garment.sizeLabel, sizeSpecificationRevisionID: garment.sizeSpecificationRevisionID,
            sourceName: garment.sourceName, packageBytes: garment.packageBytes, geometryID: garment.geometryID,
            geometrySHA256: garment.geometrySHA256, surfaceSHA256: garment.surfaceSHA256, vertices: garment.vertices,
            indices: garment.indices, baseGarment: garment.baseGarment, color: garment.color, reference: garment.reference,
            referenceModelID: garment.referenceModelID, referenceName: garment.referenceName,
            referenceSourceSHA256: garment.referenceSourceSHA256, bodySurfaceSHA256: garment.bodySurfaceSHA256,
            baseGarmentSurfaceSHA256: garment.baseGarmentSurfaceSHA256,
            previewTarget: garment.previewTarget, placement: garment.placement, prepared: garment.prepared
        )
    }
}
