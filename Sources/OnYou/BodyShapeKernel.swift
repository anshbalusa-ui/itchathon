import Foundation
import simd

struct BodyShapeKernel: Sendable {
  private let chest: Section
  private let waist: Section
  private let hips: Section
  private let shoulders: Float

  init(reference: RendererMesh) throws {
    guard let chest = Self.torsoSection(reference, at: 1.30),
          let waist = Self.torsoSection(reference, at: 1.08),
          let hips = Self.torsoSection(reference, at: 0.91),
          let shoulders = Self.torsoSection(reference, at: 1.44) else {
      throw CocoaError(.coderReadCorrupt)
    }
    self.chest = chest
    self.waist = waist
    self.hips = hips
    self.shoulders = shoulders.maximumX - shoulders.minimumX
  }

  func shape(
    _ mesh: RendererMesh, to measurements: BodyMeasurements, shortsBand: ClosedRange<Float>? = nil
  ) throws -> RendererMesh {
    guard measurements.isValid else { throw CocoaError(.validationMissingMandatoryProperty) }
    let heightScale = Float(measurements.height / 180)
    let hipScale = Float(measurements.hips / 100) / hips.perimeter
    let waistScale = Float(measurements.waist / 100) / waist.perimeter
    let chestScale = Float(measurements.chest / 100) / chest.perimeter
    let shoulderWidth = Float(measurements.shoulders / 100)
    let shoulderShift = (shoulderWidth - shoulders * heightScale) * 0.5
    // Translate the lower arm as a unit. Its girth does not follow the
    // waist/chest scale at the height where a hand happens to hang.
    let armShift = max(shoulderShift, max(
      chest.maximumX * (chestScale - heightScale),
      waist.maximumX * (waistScale - heightScale)
    ))
    let knots: [(y: Float, width: Float, depth: Float)] = [
      (0.60, heightScale, heightScale),
      (0.91, hipScale, hipScale),
      (1.08, waistScale, waistScale),
      (1.30, chestScale, chestScale),
      (1.44, shoulderWidth / shoulders, heightScale),
      (1.57, heightScale, heightScale)
    ]
    let centerZ: Float = 0.055
    var bounds = (minimum: SIMD3<Float>(repeating: .infinity), maximum: SIMD3<Float>(repeating: -.infinity))
    var vertices: [RendererVertex] = []
    vertices.reserveCapacity(mesh.vertices.count)
    for (i, vertex) in mesh.vertices.enumerated() {
      if i.isMultiple(of: 1024) { try Task.checkCancellation() }
      let p = vertex.position
      var width = heightScale, depth = heightScale
      if p.y > knots[0].y && p.y < knots[5].y {
        var j = 1
        while p.y > knots[j].y { j += 1 }
        let a = knots[j - 1], b = knots[j]
        let t = Self.ease((p.y - a.y) / (b.y - a.y))
        width = a.width + (b.width - a.width) * t
        depth = a.depth + (b.depth - a.depth) * t
      }
      // The inner radius follows the pinned A-pose's torso/arm gap.
      // A monotone transition leaves room for even a wide torso and short
      // stature without folding the arm root in on itself.
      let start = 0.174 + max(0, 1.30 - p.y) * 0.16
      let shoulderBlend = Self.ease((p.y - 1.30) / 0.14)
      let neckBlend = Self.ease((p.y - 1.50) / 0.08)
      let shift = (armShift + (shoulderShift - armShift) * shoulderBlend) * (1 - neckBlend)
      let end = max(start + 0.062, (start * width - shift + 0.04) / heightScale)
      let radius = abs(p.x)
      let x = Self.mapRadius(radius, width: width, heightScale: heightScale, start: start, end: end, shift: shift)
      let armWeight = Self.ease((radius - start) / (end - start))
      depth += (heightScale - depth) * armWeight
      if let band = shortsBand, band.contains(p.y) {
        // Slight silhouette relief on the covered surface, not a second shell.
        // It tapers to zero at the shared seams and cannot squeeze the thighs together.
        let edge = min(p.y - band.lowerBound, band.upperBound - p.y)
        depth *= 1 + 0.055 * Self.ease(edge / 0.035)
      }
      let position = SIMD3(p.x < 0 ? -x : x, p.y * heightScale, centerZ + (p.z - centerZ) * depth)
      vertices.append(RendererVertex(position: position, normal: .zero))
      bounds.minimum = simd_min(bounds.minimum, position)
      bounds.maximum = simd_max(bounds.maximum, position)
    }
    // Corner-angle weights keep normals continuous even where a material
    // boundary splits one triangle into several unequal triangles.
    for face in stride(from: 0, to: mesh.indices.count, by: 3) {
      if face.isMultiple(of: 3072) { try Task.checkCancellation() }
      let a = Int(mesh.indices[face]), b = Int(mesh.indices[face + 1]), c = Int(mesh.indices[face + 2])
      let ab = vertices[b].position - vertices[a].position
      let ac = vertices[c].position - vertices[a].position
      let bc = vertices[c].position - vertices[b].position
      let cross = simd_cross(ab, ac), area = simd_length(cross)
      guard area > 1e-12 else { continue }
      let n = cross / area
      vertices[a].normal += n * atan2(area, simd_dot(ab, ac))
      vertices[b].normal += n * atan2(area, simd_dot(-ab, bc))
      vertices[c].normal += n * atan2(area, simd_dot(ac, bc))
    }
    for i in vertices.indices {
      let n = vertices[i].normal
      vertices[i].normal = simd_length_squared(n) > 1e-12 ? simd_normalize(n) : mesh.vertices[i].normal
    }
    return RendererMesh(vertices: vertices, indices: mesh.indices, minimum: bounds.minimum, maximum: bounds.maximum)
  }

  private static func ease(_ value: Float) -> Float {
    let t = min(1, max(0, value))
    return t * t * (3 - 2 * t)
  }

  private static func mapRadius(
    _ radius: Float, width: Float, heightScale: Float, start: Float, end: Float, shift: Float
  ) -> Float {
    if radius <= start { return radius * width }
    if radius >= end { return radius * heightScale + shift }
    let span = end - start
    let a = start * width, b = end * heightScale + shift
    let secant = (b - a) / span
    let slopeLimit = min(1, 3 * secant / simd_length(SIMD2(width, heightScale)))
    let t = (radius - start) / span
    let s = 1 - t
    return a + (b - a) * ease(t) + t * s * span * slopeLimit * (s * width - t * heightScale)
  }

  static func circumference(_ mesh: RendererMesh, at height: Float) -> Float {
    torsoSection(mesh, at: height)?.perimeter ?? 0
  }

  private struct Section {
    var perimeter: Float = 0
    var minimumX: Float = .infinity
    var maximumX: Float = -.infinity
  }

  // Follow the connected intersection of the original edges with the plane.
  // A convex hull both drops wide torsos and can accidentally include hands.
  private static func torsoSection(_ mesh: RendererMesh, at height: Float) -> Section? {
    var points: [UInt32: SIMD2<Float>] = [:]
    var incident: [UInt32: [Int]] = [:]
    var segments: [(UInt32, UInt32)] = []
    func intersection(_ a: UInt16, _ b: UInt16) -> UInt32? {
      let p = mesh.vertices[Int(a)].position, q = mesh.vertices[Int(b)].position
      guard (p.y < height) != (q.y < height) else { return nil }
      let key = UInt32(min(a, b)) << 16 | UInt32(max(a, b))
      if points[key] == nil {
        let t = (height - p.y) / (q.y - p.y)
        points[key] = SIMD2(p.x + (q.x - p.x) * t, p.z + (q.z - p.z) * t)
      }
      return key
    }
    for i in stride(from: 0, to: mesh.indices.count, by: 3) {
      let a = mesh.indices[i], b = mesh.indices[i + 1], c = mesh.indices[i + 2]
      let ab = intersection(a, b), bc = intersection(b, c), ca = intersection(c, a)
      guard let first = ab ?? bc, let second = (ab != nil ? bc ?? ca : ca) else { continue }
      incident[first, default: []].append(segments.count)
      incident[second, default: []].append(segments.count)
      segments.append((first, second))
    }
    var best: Section?
    var visited = Array(repeating: false, count: segments.count)
    for seed in segments.indices where !visited[seed] {
      var section = Section()
      var pending = [seed]
      while let i = pending.popLast() {
        guard !visited[i] else { continue }
        visited[i] = true
        let (a, b) = segments[i]
        let u = points[a]!, v = points[b]!
        section.perimeter += simd_distance(u, v)
        section.minimumX = min(section.minimumX, min(u.x, v.x))
        section.maximumX = max(section.maximumX, max(u.x, v.x))
        for key in [a, b] {
          for neighbor in incident[key] ?? [] where !visited[neighbor] {
            pending.append(neighbor)
          }
        }
      }
      if section.minimumX < 0, section.maximumX > 0, section.perimeter > (best?.perimeter ?? 0) {
        best = section
      }
    }
    return best
  }
}
