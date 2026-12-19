import Foundation
import simd

struct ReferenceAvatarGeometry: Sendable {
  let mesh: RendererMesh
  /// All triangles share one vertex buffer. The remainder use the shorts material.
  let skinIndexCount: Int
}

actor ReferenceAvatarGenerator {
  static let shared = ReferenceAvatarGenerator()

  // Seams sit between vertex rings of the pinned CC0 mesh, below the hands.
  private static let shortsBand: ClosedRange<Float> = 0.66166...0.99601
  private struct Template {
    let geometry: ReferenceAvatarGeometry
    let kernel: BodyShapeKernel
  }
  private var template: Template?

  func generate(_ measurements: BodyMeasurements) throws -> ReferenceAvatarGeometry {
    try Task.checkCancellation()
    let prepared: Template
    if let template {
      prepared = template
    } else {
      prepared = try Self.prepare(HumanShowcaseAssets.load().body)
      template = prepared
    }
    let mesh = try prepared.kernel.shape(prepared.geometry.mesh, to: measurements, shortsBand: Self.shortsBand)
    return ReferenceAvatarGeometry(mesh: mesh, skinIndexCount: prepared.geometry.skinIndexCount)
  }

  private static func prepare(_ source: RendererMesh) throws -> Template {
    var vertices = source.vertices
    let hem = try split(source.indices, at: shortsBand.lowerBound, vertices: &vertices)
    let waist = try split(hem.above, at: shortsBand.upperBound, vertices: &vertices)
    var triangles = hem.below
    triangles.reserveCapacity(hem.below.count + waist.above.count + waist.below.count)
    triangles.append(contentsOf: waist.above)
    let skinIndexCount = triangles.count
    triangles.append(contentsOf: waist.below)
    let surface = RendererMesh(vertices: vertices, indices: triangles, minimum: source.minimum, maximum: source.maximum)
    return Template(geometry: ReferenceAvatarGeometry(mesh: surface, skinIndexCount: skinIndexCount),
                    kernel: try BodyShapeKernel(reference: source))
  }

  /// Split only straddling triangles. Both sides share each cut vertex, so the
  /// waist and hems are welded and the covered body cannot show through.
  private static func split(
    _ indices: [UInt16], at level: Float, vertices: inout [RendererVertex]
  ) throws -> (below: [UInt16], above: [UInt16]) {
    var below: [UInt16] = [], above: [UInt16] = []
    var intersections: [UInt32: UInt16] = [:]
    func cut(_ a: UInt16, _ b: UInt16) throws -> UInt16 {
      let key = UInt32(min(a, b)) << 16 | UInt32(max(a, b))
      if let existing = intersections[key] { return existing }
      let p = vertices[Int(a)], q = vertices[Int(b)]
      if p.position.y == level { return a }
      if q.position.y == level { return b }
      guard let index = UInt16(exactly: vertices.count) else { throw HumanShowcaseAssetFailure.rejectedPayload }
      let t = (level - p.position.y) / (q.position.y - p.position.y)
      var position = p.position + (q.position - p.position) * t
      position.y = level
      let normal = simd_normalize(p.normal + (q.normal - p.normal) * t)
      vertices.append(RendererVertex(position: position, normal: normal))
      intersections[key] = index
      return index
    }
    func append(_ polygon: [UInt16], to destination: inout [UInt16]) {
      for i in 1..<(polygon.count - 1) {
        let a = polygon[0], b = polygon[i], c = polygon[i + 1]
        if a != b && b != c && c != a { destination.append(a); destination.append(b); destination.append(c) }
      }
    }
    for i in stride(from: 0, to: indices.count, by: 3) {
      if i.isMultiple(of: 3072) { try Task.checkCancellation() }
      let a = indices[i], b = indices[i + 1], c = indices[i + 2]
      let aBelow = vertices[Int(a)].position.y < level
      let bBelow = vertices[Int(b)].position.y < level
      let cBelow = vertices[Int(c)].position.y < level
      if aBelow == bBelow && bBelow == cBelow {
        if aBelow { below.append(contentsOf: indices[i...i + 2]) }
        else { above.append(contentsOf: indices[i...i + 2]) }
        continue
      }
      var lower: [UInt16] = [], upper: [UInt16] = []
      for (from, to, fromBelow, toBelow) in [(a, b, aBelow, bBelow), (b, c, bBelow, cBelow), (c, a, cBelow, aBelow)] {
        if fromBelow { lower.append(from) } else { upper.append(from) }
        if fromBelow != toBelow {
          let intersection = try cut(from, to)
          lower.append(intersection)
          upper.append(intersection)
        }
      }
      append(lower, to: &below)
      append(upper, to: &above)
    }
    return (below, above)
  }
}
