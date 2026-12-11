import Foundation
import simd

/// The transform maps the package's canonical, high-shoulder local metres into
/// the registered target frame. The renderer uses it on the node, not its mesh.
struct RigidGarmentPlacement {
    private let matrix: simd_double4x4

    init?(right: SIMD3<Double>, up: SIMD3<Double>, front: SIMD3<Double>, highShoulder: SIMD3<Double>) {
        let tolerance = 1e-6
        guard Self.isFinite(right), Self.isFinite(up), Self.isFinite(front), Self.isFinite(highShoulder),
              abs(highShoulder.x) <= 10, abs(highShoulder.y) <= 10, abs(highShoulder.z) <= 10,
              abs(simd_length_squared(right) - 1) <= tolerance,
              abs(simd_length_squared(up) - 1) <= tolerance,
              abs(simd_length_squared(front) - 1) <= tolerance,
              abs(simd_dot(right, up)) <= tolerance,
              abs(simd_dot(right, front)) <= tolerance,
              abs(simd_dot(up, front)) <= tolerance,
              simd_dot(simd_cross(right, up), front) >= 1 - tolerance else { return nil }
        // Re-orthogonalize only after validating the supplied basis to within
        // the numerical tolerance; the applied transform has no scale.
        let x = simd_normalize(right)
        let y = simd_normalize(up - simd_dot(x, up) * x)
        let z = simd_cross(x, y)
        matrix = simd_double4x4(SIMD4(x, 0), SIMD4(y, 0), SIMD4(z, 0), SIMD4(highShoulder, 1))
    }

    var sceneTransform: simd_float4x4 {
        let (x, y, z, t) = matrix.columns
        return simd_float4x4(SIMD4<Float>(x), SIMD4<Float>(y), SIMD4<Float>(z), SIMD4<Float>(t))
    }
    var translation: SIMD3<Float> {
        let c = matrix.columns.3
        return SIMD3(Float(c.x), Float(c.y), Float(c.z))
    }

    func transformed(_ point: SIMD3<Double>) -> SIMD3<Double> {
        let result = matrix * SIMD4(point, 1)
        return SIMD3(result.x, result.y, result.z)
    }

    fileprivate static func isFinite(_ point: SIMD3<Double>) -> Bool { point.x.isFinite && point.y.isFinite && point.z.isFinite }
}

struct PublishedPreviewTarget {
    enum Source { case authoredReference, nonpersonalFixture, nativeCapturedSurface, proceduralIllustration, statisticalCompletion }
    enum Integrity { case admittedIndexedSurface, verifiedSavedFile, invalid }
    enum Unit { case meters, unknown }
    enum Scale { case authoredMeters, fixtureMeters, independentlyVerifiedMeters, unverifiedDepthEstimate, legacyReferenceHeight, unknown }
    enum Pose { case authoredStanding, registeredStanding, unsupported, unknown }
    enum Category { case tee, unsupported }
    enum Region { case upperTorso }
    enum Issue: Hashable {
        case unsupportedGarment, unsupportedAvatarGeometry, invalidGeometry, insufficientScaleEvidence, insufficientOrientationEvidence
        case unsupportedPose, missingPlacementInformation, invalidPlacement, noSavedAvatar
        case incompatibleRegistration

        var explanation: String {
            switch self {
            case .unsupportedGarment: "This garment category is not supported."
            case .unsupportedAvatarGeometry: "This avatar source is not supported for published garment previews."
            case .invalidGeometry: "The saved geometry could not be verified."
            case .insufficientScaleEvidence: "The scan’s real-world scale is not independently verified for placement."
            case .insufficientOrientationEvidence: "The scan’s anatomical front and up directions are not registered."
            case .unsupportedPose: "No compatible standing pose is registered."
            case .missingPlacementInformation: "No registered high-shoulder attachment is available."
            case .invalidPlacement: "The registered placement is outside the supported avatar bounds."
            case .noSavedAvatar: "No saved avatar is available to check."
            case .incompatibleRegistration: "The registration version or scan identity does not match the accepted avatar."
            }
        }
    }
    enum Admission {
        case authoredReference(RigidGarmentPlacement)
        case illustrativeFixture(RigidGarmentPlacement)
        case personal(RigidGarmentPlacement)
        case unavailable([Issue])
    }
    struct Registration {
        let frameID: String
        let provenance: String
        var right: SIMD3<Double>
        var up: SIMD3<Double>
        var front: SIMD3<Double>
        var highShoulder: SIMD3<Double>?
    }
    struct Bounds {
        let minimum: SIMD3<Double>
        let maximum: SIMD3<Double>

        var valid: Bool {
            RigidGarmentPlacement.isFinite(minimum) && RigidGarmentPlacement.isFinite(maximum)
                && (0..<3).allSatisfy { maximum[$0] > minimum[$0] && maximum[$0] - minimum[$0] <= 3 }
        }
        func contains(_ point: SIMD3<Double>) -> Bool {
            (0..<3).allSatisfy { point[$0] >= minimum[$0] && point[$0] <= maximum[$0] }
        }
    }

    /// Body-side input. Only pass evidence computed by the app for the accepted
    /// scan and the exact metric scene receiving the garment, never a package.
    struct PersonalRegistration {
        let schemaVersion: Int
        let avatarID: UUID
        let avatarSHA256: String
        let metersPerSceneUnit: Double
        let independentScaleEvidence: String
        let pose: Pose
        let region: Region?
        let frame: Registration
        let bounds: Bounds
    }

    let id: UUID
    let geometrySHA256: String
    var source: Source
    var integrity: Integrity
    var unit: Unit
    var scale: Scale
    var pose: Pose
    var region: Region?
    var registration: Registration?
    var bounds: Bounds?

    static func savedScan(_ record: AvatarScanRecord) -> Self {
        // Even a hash-verified USDZ with LiDAR scale does not identify which
        // frame, anatomical front, pose or upper-torso shoulder anchor to use.
        Self(id: record.id, geometrySHA256: record.sha256, source: .nativeCapturedSurface,
             integrity: record.isValid ? .verifiedSavedFile : .invalid, unit: .unknown,
             scale: record.usesDepthScale == true ? .unverifiedDepthEstimate : .legacyReferenceHeight,
             pose: .unknown, region: nil, registration: nil, bounds: nil)
    }

    static func admit(_ asset: AvatarScanAsset, registration: PersonalRegistration?) -> Admission {
        var target = savedScan(asset.record)
        guard target.integrity == .verifiedSavedFile else { return .unavailable([.invalidGeometry]) }
        guard let registration else { return target.admit(.tee) }
        guard registration.schemaVersion == 1, registration.avatarID == target.id,
              registration.avatarSHA256 == target.geometrySHA256 else { return .unavailable([.incompatibleRegistration]) }
        if registration.metersPerSceneUnit == 1,
           !registration.independentScaleEvidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            target.unit = .meters
            target.scale = .independentlyVerifiedMeters
        }
        target.pose = registration.pose
        target.region = registration.region
        target.registration = registration.frame
        target.bounds = registration.bounds
        let admission = target.admit(.tee, registeredAsset: true)
        guard case .personal = admission else { return admission }
        // Reuse the store's digest of the accepted USDZ. The caller renders
        // that same asset in the registered frame, not a substitute model.
        guard (try? AvatarScanStore.digest(asset.url)) == target.geometrySHA256 else { return .unavailable([.invalidGeometry]) }
        return admission
    }

    func admit(_ category: Category) -> Admission { admit(category, registeredAsset: false) }

    private func admit(_ category: Category, registeredAsset: Bool) -> Admission {
        guard category == .tee else { return .unavailable([.unsupportedGarment]) }
        guard integrity != .invalid,
              geometrySHA256.utf8.count == 64,
              geometrySHA256.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              bounds?.valid != false else { return .unavailable([.invalidGeometry]) }
        switch source {
        case .proceduralIllustration, .statisticalCompletion: return .unavailable([.unsupportedAvatarGeometry])
        case .authoredReference, .nonpersonalFixture, .nativeCapturedSurface: break
        }
        var issues: [Issue] = []
        let requiredScale: Scale
        switch source {
        case .authoredReference: requiredScale = .authoredMeters
        case .nativeCapturedSurface: requiredScale = .independentlyVerifiedMeters
        default: requiredScale = .fixtureMeters
        }
        if unit != .meters || scale != requiredScale {
            issues.append(.insufficientScaleEvidence)
        }
        if source == .authoredReference ? pose != .authoredStanding : pose != .registeredStanding {
            issues.append(.unsupportedPose)
        }
        let orientation = registration.flatMap { frame in
            RigidGarmentPlacement(right: frame.right, up: frame.up, front: frame.front, highShoulder: .zero)
        }
        if orientation == nil { issues.append(.insufficientOrientationEvidence) }
        if region != .upperTorso || registration?.frameID.isEmpty != false || registration?.provenance.isEmpty != false
            || registration?.highShoulder == nil || bounds == nil { issues.append(.missingPlacementInformation) }
        guard issues.isEmpty, let frame = registration, let origin = frame.highShoulder, let bounds else { return .unavailable(issues) }
        guard source == .nativeCapturedSurface ? registeredAsset && integrity == .verifiedSavedFile
                                             : integrity == .admittedIndexedSurface else { return .unavailable([.unsupportedAvatarGeometry]) }
        guard bounds.contains(origin), let placement = RigidGarmentPlacement(right: frame.right, up: frame.up, front: frame.front, highShoulder: origin) else {
            return .unavailable([.invalidPlacement])
        }
        switch source {
        case .authoredReference: return .authoredReference(placement)
        case .nativeCapturedSurface: return .personal(placement)
        default: return .illustrativeFixture(placement)
        }
    }
}
