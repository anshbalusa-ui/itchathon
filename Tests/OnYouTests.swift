import XCTest
import simd
@testable import FitCheck

final class OnYouTests: XCTestCase {
  func testLocalizedInputAndUnitRoundTripsAtRangeEdges() {
    let locale = Locale(identifier: "fr_FR")
    for upper in [false, true] {
      var measurements = BodyMeasurements.example
      for field in BodyMeasurementField.allCases {
        measurements[field] = upper ? field.range.upperBound : field.range.lowerBound
      }
      let inches = Dictionary(uniqueKeysWithValues: BodyMeasurementField.allCases.map {
        ($0, (measurements[$0] / 2.54).formatted(.number.locale(locale).grouping(.never).precision(.fractionLength(0...2))))
      })
      XCTAssertEqual(BodyMeasurements.parse(inches, unit: .inches, locale: locale), measurements)
      var invalid = inches
      invalid[.height] = "185abc"
      XCTAssertNil(BodyMeasurements.parse(invalid, unit: .inches, locale: locale))
      invalid[.height] = ""
      XCTAssertNil(BodyMeasurements.parse(invalid, unit: .inches, locale: locale))
    }
  }

  func testMeasurementShapesMatchTorsoSectionsAndHeight() throws {
    let base = try HumanShowcaseAssets.load().body
    let kernel = try BodyShapeKernel(reference: base)
    let values = BodyMeasurements(height: 190, chest: 100, waist: 85, hips: 105, shoulders: 47)
    let mesh = try kernel.shape(base, to: values)
    XCTAssertEqual(mesh.maximum.y, 1.9, accuracy: 0.001)
    XCTAssertEqual(BodyShapeKernel.circumference(mesh, at: 1.30 * 190 / 180), 1.0, accuracy: 0.015)
    XCTAssertEqual(BodyShapeKernel.circumference(mesh, at: 1.08 * 190 / 180), 0.85, accuracy: 0.015)
    XCTAssertEqual(BodyShapeKernel.circumference(mesh, at: 0.91 * 190 / 180), 1.05, accuracy: 0.015)
    XCTAssertEqual(mesh.indices, base.indices)
    XCTAssertTrue(mesh.vertices.allSatisfy { abs(simd_length($0.normal) - 1) < 0.001 })
    var changed = values
    changed.waist = 105
    let wider = try kernel.shape(base, to: changed)
    XCTAssertEqual(BodyShapeKernel.circumference(wider, at: 1.08 * 190 / 180), 1.05, accuracy: 0.02)
    XCTAssertEqual(wider.maximum.y, mesh.maximum.y, accuracy: 0.001)
  }

  func testInvalidAndExtremeMeasurements() throws {
    let base = try HumanShowcaseAssets.load().body
    let kernel = try BodyShapeKernel(reference: base)
    for field in BodyMeasurementField.allCases {
      var invalid = BodyMeasurements.example
      invalid[field] = .nan
      XCTAssertFalse(invalid.isValid)
      XCTAssertThrowsError(try kernel.shape(base, to: invalid))
      for edge in [field.range.lowerBound, field.range.upperBound] {
        var extreme = BodyMeasurements.example
        extreme[field] = edge
        let shaped = try kernel.shape(base, to: extreme)
        XCTAssertTrue(shaped.vertices.allSatisfy { vertex in
          let p = vertex.position
          return p.x.isFinite && p.y.isFinite && p.z.isFinite && simd_length(vertex.normal).isFinite
        })
      }
    }
  }

  func testReferenceCoverageSharesAClosedSurfaceAcrossBodyShapes() async throws {
    let configurations = [
      BodyMeasurements.example,
      BodyMeasurements(height: 152, chest: 112, waist: 112, hips: 122, shoulders: 39),
      BodyMeasurements(height: 198, chest: 86, waist: 67, hips: 88, shoulders: 49),
      BodyMeasurements(height: 120, chest: 170, waist: 170, hips: 180, shoulders: 28),
      BodyMeasurements(height: 220, chest: 60, waist: 45, hips: 65, shoulders: 65)
    ]
    let generator = ReferenceAvatarGenerator()
    let source = try HumanShowcaseAssets.load().body
    var topology: [UInt16]?
    for measurements in configurations {
      let avatar = try await generator.generate(measurements)
      let mesh = avatar.mesh
      XCTAssertEqual(mesh.maximum.y - mesh.minimum.y, Float(measurements.height / 100), accuracy: 0.001)
      XCTAssertTrue(mesh.vertices.allSatisfy {
        $0.position.x.isFinite && $0.position.y.isFinite && $0.position.z.isFinite
          && abs(simd_length($0.normal) - 1) < 0.001
      })
      XCTAssertTrue(stride(from: 0, to: mesh.indices.count, by: 3).allSatisfy { i in
        let a = mesh.vertices[Int(mesh.indices[i])].position
        let b = mesh.vertices[Int(mesh.indices[i + 1])].position
        let c = mesh.vertices[Int(mesh.indices[i + 2])].position
        return simd_length(simd_cross(b - a, c - a)) > 1e-9
      }, "No collapsed faces at \(measurements)")
      XCTAssertLessThan(mesh.indices.count, source.indices.count * 11 / 10)
      if let topology {
        XCTAssertEqual(mesh.indices, topology)
      } else {
        topology = mesh.indices
        assertWeldedCoverage(avatar)
      }
    }
  }

  func testTorsoMeasurementsDoNotStretchHandsAndShoulderWidthUsesMeters() throws {
    let source = try HumanShowcaseAssets.load().body
    let kernel = try BodyShapeKernel(reference: source)
    let small = try kernel.shape(source, to: .example)
    var broad = BodyMeasurements.example
    broad.chest = 148; broad.waist = 142; broad.hips = 156; broad.shoulders = 56
    let wide = try kernel.shape(source, to: broad)
    let hand = source.vertices.indices.filter { source.vertices[$0].position.x > 0.49 }
    let anchor = try XCTUnwrap(hand.first)
    let distortion = hand.map { i in
      let before = small.vertices[i].position - small.vertices[anchor].position
      let after = wide.vertices[i].position - wide.vertices[anchor].position
      return simd_distance(before, after)
    }.max()
    XCTAssertLessThan(try XCTUnwrap(distortion), 0.001)
    XCTAssertEqual(BodyShapeKernel.circumference(wide, at: 1.08 * 175 / 180), 1.42, accuracy: 0.02)

    let y: Float = 1.44 * 175 / 180
    var minimumX: Float = .infinity, maximumX: Float = -.infinity
    for i in stride(from: 0, to: wide.indices.count, by: 3) {
      for j in 0..<3 {
        let p = wide.vertices[Int(wide.indices[i + j])].position
        let q = wide.vertices[Int(wide.indices[i + (j + 1) % 3])].position
        guard (p.y < y) != (q.y < y) else { continue }
        let x = p.x + (q.x - p.x) * (y - p.y) / (q.y - p.y)
        minimumX = min(minimumX, x); maximumX = max(maximumX, x)
      }
    }
    XCTAssertEqual(maximumX - minimumX, 0.56, accuracy: 0.012)
  }

  private func assertWeldedCoverage(_ avatar: ReferenceAvatarGeometry, file: StaticString = #filePath, line: UInt = #line) {
    let mesh = avatar.mesh
    var edges: [UInt32: (sum: Int, faces: Int, covered: Int)] = [:]
    var volume: Float = 0
    var shortsReach: Float = 0
    for i in stride(from: 0, to: mesh.indices.count, by: 3) {
      let covered = i >= avatar.skinIndexCount
      let a = mesh.indices[i], b = mesh.indices[i + 1], c = mesh.indices[i + 2]
      let p = mesh.vertices[Int(a)].position, q = mesh.vertices[Int(b)].position, r = mesh.vertices[Int(c)].position
      if covered { shortsReach = max(shortsReach, max(abs(p.x), max(abs(q.x), abs(r.x)))) }
      volume += simd_dot(p, simd_cross(q, r)) / 6
      for (u, v) in [(a, b), (b, c), (c, a)] {
        let key = UInt32(min(u, v)) << 16 | UInt32(max(u, v))
        edges[key, default: (0, 0, 0)].sum += u < v ? 1 : -1
        edges[key, default: (0, 0, 0)].faces += 1
        if covered { edges[key, default: (0, 0, 0)].covered += 1 }
      }
    }
    XCTAssertLessThan(shortsReach, 0.28, "The shorts do not reach the hands", file: file, line: line)
    XCTAssertGreaterThan(volume, 0, file: file, line: line)
    XCTAssertTrue(edges.values.allSatisfy { $0.sum == 0 && $0.faces == 2 }, file: file, line: line)
    var seams: [UInt16: [UInt16]] = [:]
    for (key, edge) in edges where edge.covered == 1 {
      let a = UInt16(key >> 16), b = UInt16(truncatingIfNeeded: key)
      seams[a, default: []].append(b)
      seams[b, default: []].append(a)
    }
    XCTAssertTrue(seams.values.allSatisfy { $0.count == 2 }, file: file, line: line)
    var loops = 0
    var unvisited = Set(seams.keys)
    while let seed = unvisited.popFirst() {
      loops += 1
      var pending = [seed]
      while let index = pending.popLast() {
        for next in seams[index] ?? [] where unvisited.remove(next) != nil { pending.append(next) }
      }
    }
    XCTAssertEqual(loops, 3, "One waist seam and two leg seams", file: file, line: line)
  }

  @MainActor
  func testPersistenceHistoryAndDeletionDoNotChangeCurrentBody() throws {
    let name = "OnYouTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = OnYouStore(defaults: defaults)
    XCTAssertNil(store.current)
    XCTAssertTrue(store.save(.example))
    var next = BodyMeasurements.example
    next.waist = 90
    XCTAssertTrue(store.save(next))
    XCTAssertEqual(store.history.count, 2)
    XCTAssertTrue(store.save(next))
    XCTAssertEqual(store.history.count, 2)
    store.delete(IndexSet(integer: 0))
    XCTAssertEqual(store.current, next)
    let reopened = OnYouStore(defaults: defaults)
    XCTAssertEqual(reopened.current, next)
    XCTAssertEqual(reopened.history.count, 1)
    XCTAssertEqual(reopened.history.first?.measurements, .example)
  }

  @MainActor
  func testCorruptStorageIsRetainedAndInvalidSaveRejected() throws {
    let name = "OnYouTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let corrupt = Data("corrupt".utf8)
    defaults.set(corrupt, forKey: "on-you.measurements.v1")
    let store = OnYouStore(defaults: defaults)
    XCTAssertNotNil(store.storageError)
    XCTAssertEqual(defaults.data(forKey: "on-you.measurements.v1"), corrupt)
    var invalid = BodyMeasurements.example
    invalid.height = -10
    XCTAssertFalse(store.save(invalid))
    XCTAssertNil(store.current)
    XCTAssertEqual(defaults.data(forKey: "on-you.measurements.v1"), corrupt)
  }
  @MainActor
  func testSuccessfulSaveAndDeleteClearStorageErrors() throws {
    let name = "OnYouTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = OnYouStore(defaults: defaults)
    var invalid = BodyMeasurements.example
    invalid.height = -10
    XCTAssertFalse(store.save(invalid))
    XCTAssertNotNil(store.storageError)
    XCTAssertTrue(store.save(.example))
    XCTAssertNil(store.storageError)
    XCTAssertFalse(store.save(invalid))
    XCTAssertTrue(store.save(.example))
    XCTAssertNil(store.storageError)
    XCTAssertFalse(store.save(invalid))
    store.delete(IndexSet(integer: 0))
    XCTAssertNil(store.storageError)
  }

}
