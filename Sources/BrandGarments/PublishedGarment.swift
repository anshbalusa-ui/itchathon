import CoreFoundation
import CryptoKit
import Foundation
import Observation
import SceneKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import simd
struct PublishedGarment: Identifiable {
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
    var translation: SIMD3<Float> { placement.translation }
    var id: UUID { localID }
    var sourceSize: String { "\(sourceName) · \(ByteCountFormatter.string(fromByteCount: Int64(packageBytes.count), countStyle: .file))" }
}

enum PublishedGarmentFailure: Error, LocalizedError {
    case malformed, limit, integrity, incompatible, conflict
    var errorDescription: String? {
        switch self {
        case .malformed: "This garment package is malformed or uses unsupported fields."
        case .limit: "This garment package is larger than the supported limit."
        case .integrity: "This garment package failed its integrity checks."
        case .incompatible: "This garment package uses an unsupported reference model or coordinate system."
        case .conflict: "This publication already exists with different package bytes."
        }
    }
}

enum PublishedGarmentPackage1 {
    private static let maxEnvelope = 8 * 1_048_576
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
        guard bytes.count <= maxEnvelope else { throw PublishedGarmentFailure.limit }
        guard safeName(sourceName) != nil else { throw PublishedGarmentFailure.malformed }
        guard String(data: bytes, encoding: .utf8) != nil,
              let root = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { throw PublishedGarmentFailure.malformed }
        try exact(root, "root")
        guard root["format"] as? String == "onyou-published-garment", integer(root["schemaVersion"]) == 1,
              let publication = uuid(root["id"]), let createdAt = iso(root["createdAt"] as? String) else { throw PublishedGarmentFailure.malformed }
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
        let coordinates = try object(root, "coordinates"); try exact(coordinates, "coordinates")
        guard coordinates["units"] as? String == "m", coordinates["handedness"] as? String == "right",
              coordinates["up"] as? String == "+Y", coordinates["front"] as? String == "+Z",
              coordinates["winding"] as? String == "counter-clockwise", coordinates["matrixOrder"] as? String == "column-major",
              coordinates["frameId"] as? String == "onyou-y-up-m", coordinates["garmentOrigin"] as? String == "high-shoulder" else { throw PublishedGarmentFailure.incompatible }
        let geometry = try object(root, "geometry"); try exact(geometry, "geometry")
        guard uuid(geometry["id"]) != nil, geometry["format"] as? String == "onyou-mesh-v1",
              let dataString = geometry["data"] as? String, let geometryData = dataString.data(using: .utf8), geometryData.count <= maxGeometry,
              integer(geometry["byteLength"]) == geometryData.count,
              let fullHash = geometry["sha256"] as? String, hash(fullHash), hex(SHA256.hash(data: geometryData)) == fullHash,
              let declaredSurfaceHash = geometry["surfaceSha256"] as? String, hash(declaredSurfaceHash) else { throw PublishedGarmentFailure.integrity }
        let model = try object(root, "reference"); try exact(model, "reference")
        let modelID = model["modelRevisionId"] as? String
        guard modelID == "2c2b9358-8c8c-5146-829e-6d9415e86969" || modelID == "b2f0c62c-9938-57ca-bc81-582fb12ba8ff",
              model["name"] as? String == (modelID == "2c2b9358-8c8c-5146-829e-6d9415e86969" ? "Fit Model A" : "Fit Model B"),
              model["poseId"] as? String == "authored-standing-v1",
              let height = number(model["heightM"]), height == (modelID == "2c2b9358-8c8c-5146-829e-6d9415e86969" ? 1.8 : 1.71),
              model["sourceSha256"] as? String == "6977bd1aeba54c9f4ef82f9d7f9b8b996d030b2758e226b61dcb9fbccfe4f6e9",
              ["bodySurfaceSha256","baseGarmentSurfaceSha256"].allSatisfy({ (model[$0] as? String).map(hash) == true }) else { throw PublishedGarmentFailure.incompatible }
        let assets = try HumanShowcaseAssets.load()
        let body = referenceMesh(assets.body, variantB: modelID == "b2f0c62c-9938-57ca-bc81-582fb12ba8ff")
        let shorts = referenceMesh(assets.shorts, variantB: modelID == "b2f0c62c-9938-57ca-bc81-582fb12ba8ff")
        guard surfaceHash(body) == model["bodySurfaceSha256"] as? String,
              surfaceHash(shorts) == model["baseGarmentSurfaceSha256"] as? String else { throw PublishedGarmentFailure.incompatible }
        guard let vertexCount = integer(geometry["vertexCount"]), let indexCount = integer(geometry["indexCount"]) else { throw PublishedGarmentFailure.malformed }
        let mesh = try decodeMesh(geometryData, vertexCount: vertexCount, indexCount: indexCount)
        guard surfaceHash(vertices: mesh.vertices, indices: mesh.indices) == declaredSurfaceHash else { throw PublishedGarmentFailure.integrity }
        guard let transform = root["garmentToReference"] as? [Any],
              transform.allSatisfy({ number($0) != nil }) else { throw PublishedGarmentFailure.incompatible }
        let anchorY = height * 1.5 / 1.8
        let expectedTransform: [Double] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, anchorY, 0.055, 1]
        guard transform.compactMap(number) == expectedTransform else { throw PublishedGarmentFailure.incompatible }
        let target = PublishedPreviewTarget(
            id: uuid(model["modelRevisionId"])!, geometrySHA256: model["bodySurfaceSha256"] as! String,
            source: .authoredReference, integrity: .admittedIndexedSurface, unit: .meters,
            scale: .authoredMeters, pose: .authoredStanding, region: .upperTorso,
            registration: .init(frameID: "onyou-y-up-m", provenance: "Pinned authored pose and v1 preview datum",
                                right: SIMD3(1, 0, 0), up: SIMD3(0, 1, 0), front: SIMD3(0, 0, 1),
                                highShoulder: SIMD3(0, anchorY, 0.055)),
            bounds: .init(minimum: SIMD3<Double>(body.minimum), maximum: SIMD3<Double>(body.maximum))
        )
        guard case .authoredReference(let placement) = target.admit(.tee) else { throw PublishedGarmentFailure.incompatible }
        let material = try object(root, "visualMaterial"); try exact(material, "visualMaterial")
        guard let colorHex = material["color"] as? String, colorHex.range(of: "^#[0-9a-f]{6}$", options: .regularExpression) != nil else { throw PublishedGarmentFailure.malformed }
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
            sourceName: sourceName, packageBytes: bytes, geometryID: uuid(geometry["id"])!,
            geometrySHA256: fullHash, surfaceSHA256: declaredSurfaceHash,
            vertices: mesh.vertices, indices: mesh.indices, baseGarment: shorts, color: color(colorHex), reference: body,
            referenceModelID: uuid(model["modelRevisionId"])!, referenceName: model["name"] as! String,
            referenceSourceSHA256: model["sourceSha256"] as! String,
            bodySurfaceSHA256: model["bodySurfaceSha256"] as! String, baseGarmentSurfaceSHA256: model["baseGarmentSurfaceSha256"] as! String,
            previewTarget: target, placement: placement
        )
    }

    private static func decodeMesh(_ data: Data, vertexCount: Int, indexCount: Int) throws -> (vertices: [RendererVertex], indices: [UInt32]) {
        guard vertexCount >= 3, vertexCount <= 50_000, indexCount >= 3, indexCount <= 300_000, indexCount % 3 == 0,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any], Set(object.keys) == ["format", "positions", "normals", "indices"],
              object["format"] as? String == "onyou-mesh-v1",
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
        return (vertices, indices)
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
    private static func object(_ root: [String: Any], _ key: String) throws -> [String: Any] { guard let value = root[key] as? [String: Any] else { throw PublishedGarmentFailure.malformed }; return value }
    private static func integer(_ value: Any?) -> Int? { guard let n = number(value), n.rounded(.towardZero) == n, n >= 0, n <= Double(Int.max) else { return nil }; return Int(n) }
    private static func number(_ value: Any?) -> Double? { guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }; return n.doubleValue }
    private static func uuid(_ value: Any?) -> UUID? {
        guard let s = value as? String, let id = UUID(uuidString: s), id.uuidString.lowercased() == s.lowercased() else { return nil }
        let parts = s.lowercased().split(separator: "-")
        guard parts.count == 5, ["1","2","3","4","5"].contains(String(parts[2].first ?? "0")),
              "89ab".contains(parts[3].first ?? "0") else { return nil }
        return id
    }
    private static func hash(_ value: String) -> Bool { value.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil }
    private static func safeName(_ value: Any?) -> String? { safeText(value, minimum: 1, maximum: 100) }
    private static func safeText(_ value: Any?, minimum: Int = 1, maximum: Int = 8_192) -> String? {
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
    private static func color(_ hex: String) -> UIColor { let v = UInt32(hex.dropFirst(), radix: 16) ?? 0; return UIColor(red: CGFloat((v >> 16) & 255)/255, green: CGFloat((v >> 8) & 255)/255, blue: CGFloat(v & 255)/255, alpha: 1) }
}
@MainActor
@Observable
final class BrandGarmentStore {
    private(set) var garments: [PublishedGarment] = []
    var error: String?
    private let root: URL
    private let indexURL: URL
    private static let maximumPackages = 100
    private static let maximumPackageBytes = 8 * 1_048_576
    private static let maximumStoredBytes = 64 * 1_048_576
    private static let maximumIndexBytes = 64 * 1_024
    init(root: URL? = nil) {
        let base = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OnYouBrandGarments", isDirectory: true)
        self.root = base; self.indexURL = base.appendingPathComponent("index.plist")
        do {
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: base.path)
            var values = URLResourceValues(); values.isExcludedFromBackup = true; var mutable = base; try mutable.setResourceValues(values)
            try reopen()
        } catch { self.error = "Saved brand garments could not be opened safely." }
    }

    func importPackage(at url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        var temporary: URL?
        var staged: URL?
        do {
            let bytes = try readPackage(at: url)
            let sourceName = String(url.lastPathComponent.prefix(100))
            let garment = try PublishedGarmentPackage1.decode(bytes, sourceName: sourceName)
            if let existing = garments.first(where: { $0.publicationID == garment.publicationID }) {
                guard existing.packageBytes == bytes else { throw PublishedGarmentFailure.conflict }
                error = nil; return
            }
            var entries = try indexEntries()
            guard !entries.contains(where: { $0.publicationID == garment.publicationID }) else { throw PublishedGarmentFailure.conflict }
            let storedBytes = try indexedPackageBytes(entries)
            guard entries.count < Self.maximumPackages, storedBytes <= Self.maximumStoredBytes - bytes.count else { throw PublishedGarmentFailure.limit }
            let destination = root.appendingPathComponent(garment.localID.uuidString + ".onyougarment")
            let staging = root.appendingPathComponent(UUID().uuidString + ".tmp")
            temporary = staging
            try bytes.write(to: staging, options: [.completeFileProtection])
            try FileManager.default.moveItem(at: staging, to: destination)
            temporary = nil
            staged = destination
            let reopened = try PublishedGarmentPackage1.decode(readPackage(at: destination), sourceName: sourceName)
            guard reopened.publicationID == garment.publicationID, reopened.packageBytes == bytes else { throw PublishedGarmentFailure.integrity }
            entries.append(Entry(localID: garment.localID, publicationID: garment.publicationID, filename: destination.lastPathComponent, sourceName: sourceName))
            try saveIndex(entries)
            garments.append(garment)
            staged = nil
            error = nil
        } catch {
            if let temporary { try? FileManager.default.removeItem(at: temporary) }
            if let staged { try? FileManager.default.removeItem(at: staged) }
            self.error = error.localizedDescription
        }
    }

    private struct Entry: Codable { let localID: UUID; let publicationID: UUID; let filename: String; let sourceName: String }

    private func readPackage(at url: URL) throws -> Data {
        guard let fileSize = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              fileSize >= 0, fileSize <= Self.maximumPackageBytes else { throw PublishedGarmentFailure.limit }
        // Read a bounded snapshot even if a document provider changes the file
        // after the size check. Never map/copy its unbounded current contents.
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let bytes = try handle.read(upToCount: fileSize + 1) ?? Data()
        let trailing = try handle.read(upToCount: 1)
        guard bytes.count == fileSize, trailing?.isEmpty ?? true else { throw PublishedGarmentFailure.integrity }
        return bytes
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
                let packageBytes = try readPackage(at: url)
                guard storedBytes <= Self.maximumStoredBytes - packageBytes.count else { throw PublishedGarmentFailure.limit }
                storedBytes += packageBytes.count
                guard entry.sourceName.utf16.count <= 100,
                      entry.sourceName == entry.sourceName.trimmingCharacters(in: .whitespacesAndNewlines),
                      !entry.sourceName.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { throw PublishedGarmentFailure.malformed }
                let decoded = try PublishedGarmentPackage1.decode(packageBytes, sourceName: entry.sourceName)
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
            previewTarget: garment.previewTarget, placement: garment.placement
        )
    }
}

struct BrandGarmentView: View {
    let scans: AvatarScanStore
    @State private var store = BrandGarmentStore()
    @State private var importing = false
    var body: some View {
        List {
            Section {
                Button("Import published garment", systemImage: "square.and.arrow.down") { importing = true }
                    .accessibilityIdentifier("brandGarment.import")
                #if DEBUG
                Button("Import transferred package", systemImage: "tray.and.arrow.down") {
                    let inbox = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("OnYouImports", isDirectory: true)
                        .appendingPathComponent("published-garment-v1.onyougarment")
                    guard FileManager.default.fileExists(atPath: inbox.path) else {
                        store.error = "No transferred package was found at Documents/OnYouImports/published-garment-v1.onyougarment."
                        return
                    }
                    store.importPackage(at: inbox)
                }
                .accessibilityIdentifier("brandGarment.debugTransfer")
                #endif
            } footer: { Text("Only publisher-approved local preview packages are supported. Rights are declared, not independently verified.") }
            if store.garments.isEmpty {
                ContentUnavailableView("No published garments", systemImage: "tshirt", description: Text("Import a .onyougarment file to preview a published size."))
            }
            ForEach(store.garments) { garment in
                NavigationLink { PublishedGarmentDetailView(garment: garment, scans: scans) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(garment.productName).font(.headline)
                        Text("\(garment.brandName) · size \(garment.sizeLabel)").font(.subheadline)
                        Text("\(garment.sourceSize) · revision \(garment.revisionID.uuidString.prefix(8))").font(.caption).foregroundStyle(.secondary)
                        Text("Illustrative · authored reference only").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("brandGarment.item.\(garment.publicationID.uuidString)")
            }
        }
        .navigationTitle("Published garments")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls): if let url = urls.first { store.importPackage(at: url) }
            case .failure(let failure):
                let error = failure as NSError
                if error.domain != NSCocoaErrorDomain || error.code != NSUserCancelledError {
                    store.error = failure.localizedDescription
                }
            }
        }
        .alert("Published garment", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK", role: .cancel) { store.error = nil }
        } message: { Text(store.error ?? "") }
    }
}

private struct PublishedGarmentDetailView: View {
    let garment: PublishedGarment
    let scans: AvatarScanStore
    @State private var scene: SCNScene

    init(garment: PublishedGarment, scans: AvatarScanStore) {
        self.garment = garment
        self.scans = scans
        _scene = State(initialValue: PublishedGarmentScene.make(for: garment))
    }

    private var personalIssues: [PublishedPreviewTarget.Issue] {
        guard let record = scans.asset?.record else { return [scans.hasUnreadableScan ? .invalidGeometry : .noSavedAvatar] }
        if case .unavailable(let reasons) = PublishedPreviewTarget.savedScan(record).admit(.tee) { return reasons }
        return [.unsupportedAvatarGeometry]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                SceneView(scene: scene, options: [.allowsCameraControl, .autoenablesDefaultLighting])
                    .frame(height: 360)
                    .accessibilityLabel("Published garment on a nonpersonal reference body. Drag to orbit and pinch to zoom.")
                    .accessibilityIdentifier("brandGarment.scene")
                Text("\(garment.brandName) · size \(garment.sizeLabel)")
                    .font(.headline)
                Text("Revision \(garment.revisionID.uuidString.prefix(8)) · \(garment.referenceName)")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Illustrative preview on an authored nonpersonal reference. This is not a fit result for a personal scan.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Preview compatibility").font(.headline)
                    Text("Supported: \(garment.referenceName), authored reference only.")
                    Text("Personal preview unavailable").bold()
                        .accessibilityIdentifier("brandGarment.personalCompatibility")
                    ForEach(personalIssues, id: \.self) { issue in
                        Text(issue.explanation).foregroundStyle(.secondary)
                    }
                }
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
                DisclosureGroup("Source and integrity") {
                    VStack(spacing: 12) {
                        Text("\(garment.sourceSize) · revision \(garment.revisionID.uuidString)")
                            .accessibilityIdentifier("brandGarment.sourceRevision")
                        Text("Publication \(garment.publicationID.uuidString) · product \(garment.productID.uuidString)")
                            .accessibilityIdentifier("brandGarment.publicationIdentity")
                        Text("Size ID \(garment.sizeID.uuidString) · specification revision \(garment.sizeSpecificationRevisionID.uuidString)")
                            .accessibilityIdentifier("brandGarment.sizeIdentity")
                        Text("Reference \(garment.referenceName) · \(garment.referenceModelID.uuidString) · source \(garment.referenceSourceSHA256)")
                            .accessibilityIdentifier("brandGarment.referenceIdentity")
                        Text("Body surface SHA-256 \(garment.bodySurfaceSHA256) · base garment surface SHA-256 \(garment.baseGarmentSurfaceSHA256)")
                            .accessibilityIdentifier("brandGarment.referenceSurfaces")
                        Text("Geometry \(garment.geometryID.uuidString) · package SHA-256 \(garment.geometrySHA256)")
                            .accessibilityIdentifier("brandGarment.packageHash")
                        Text("Surface SHA-256 \(garment.surfaceSHA256)")
                            .accessibilityIdentifier("brandGarment.surfaceHash")
                        if let registration = garment.previewTarget.registration {
                            Text("Frame \(registration.frameID) · meters · +Y up · +Z front · high-shoulder origin")
                            Text("Placement evidence: \(registration.provenance). Not a registered personal landmark.")
                        }
                    }
                    .font(.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).textSelection(.enabled)
                    .padding(.top, 12)
                }
            }
            .padding()
        }
        .navigationTitle(garment.productName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

enum PublishedGarmentScene {
    static func make(for garment: PublishedGarment) -> SCNScene {
        let scene = SCNScene()
        add(garment.reference, color: .systemGray3, name: "authored-reference", to: scene)
        add(garment.baseGarment, color: .systemGray2, name: "authored-base-garment", to: scene)
        let node = add(garment.vertices, indices: garment.indices, color: garment.color, name: "published-garment", to: scene)
        node.simdTransform = garment.placement.sceneTransform
        let camera = SCNCamera(); camera.zNear = 0.01; camera.zFar = 20
        let cameraNode = SCNNode(); cameraNode.camera = camera; cameraNode.position = SCNVector3(0, 0.9, 2.8)
        scene.rootNode.addChildNode(cameraNode)
        return scene
    }

    private static func add(_ mesh: RendererMesh, color: UIColor, name: String, to scene: SCNScene) {
        _ = add(mesh.vertices, indices: mesh.indices, color: color, name: name, to: scene)
    }

    private static func add<Index: FixedWidthInteger>(_ vertices: [RendererVertex], indices: [Index], color: UIColor, name: String, to scene: SCNScene) -> SCNNode {
        let stride = MemoryLayout<RendererVertex>.stride
        let normalOffset = MemoryLayout<RendererVertex>.offset(of: \.normal) ?? MemoryLayout<SIMD3<Float>>.stride
        let vertexData = vertices.withUnsafeBufferPointer { buffer in
            Data(bytes: buffer.baseAddress!, count: buffer.count * stride)
        }
        let vertexSource = SCNGeometrySource(data: vertexData, semantic: .vertex, vectorCount: vertices.count,
                                              usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: MemoryLayout<Float>.size,
                                              dataOffset: 0, dataStride: stride)
        let normals = SCNGeometrySource(data: vertexData, semantic: .normal, vectorCount: vertices.count,
                                        usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: MemoryLayout<Float>.size,
                                        dataOffset: normalOffset, dataStride: stride)
        let geometry = SCNGeometry(sources: [vertexSource, normals], elements: [element(indices)])
        let material = SCNMaterial(); material.diffuse.contents = color; material.lightingModel = .lambert; material.isDoubleSided = true
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry); node.name = name; scene.rootNode.addChildNode(node)
        return node
    }

    private static func element<Index: FixedWidthInteger>(_ indices: [Index]) -> SCNGeometryElement {
        let data = indices.withUnsafeBufferPointer { buffer in
            Data(bytes: buffer.baseAddress!, count: buffer.count * MemoryLayout<Index>.size)
        }
        return SCNGeometryElement(data: data, primitiveType: .triangles, primitiveCount: indices.count / 3, bytesPerIndex: MemoryLayout<Index>.size)
    }
}
