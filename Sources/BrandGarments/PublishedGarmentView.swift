import SceneKit
import SwiftUI
import UIKit

struct BrandGarmentView: View {
    let scans: AvatarScanStore
    let store: BrandGarmentStore
    @State private var importing = false
    var body: some View {
        List {
            Section {
                Button("Import published garment", systemImage: "square.and.arrow.down") { importing = true }
                    .accessibilityIdentifier("brandGarment.import")
#if DEBUG
                Button("Load pattern-derived test fixture", systemImage: "shippingbox") {
                    guard let url = Bundle.main.url(forResource: "prepared-tee-v2", withExtension: "onyougarment") else {
                        store.error = "The bundled prepared tee fixture is unavailable."
                        return
                    }
                    Task { await store.importPackage(at: url) }
                }
                .accessibilityIdentifier("brandGarment.debugPreparedFixture")
                Button("Import transferred package", systemImage: "tray.and.arrow.down") {
                    let inbox = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("OnYouImports", isDirectory: true)
                        .appendingPathComponent("published-garment-v1.onyougarment")
                    guard FileManager.default.fileExists(atPath: inbox.path) else {
                        store.error = "No transferred package was found at Documents/OnYouImports/published-garment-v1.onyougarment."
                        return
                    }
                    Task { await store.importPackage(at: inbox) }
                }
                .accessibilityIdentifier("brandGarment.debugTransfer")
#endif
            } footer: { Text("Only publisher-approved local preview packages are supported. Rights are declared, not independently verified.") }
            .disabled(store.isImporting)
            if store.isImporting {
                ProgressView("Checking garment…")
            } else if store.garments.isEmpty {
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
            case .success(let urls):
                if let url = urls.first { Task { await store.importPackage(at: url) } }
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
    @State private var isGarmentVisible = true
    @State private var facing: GarmentFacing = .front

    private enum GarmentFacing: String { case front, back }

    @State private var cameraRequest = 0

    init(garment: PublishedGarment, scans: AvatarScanStore) {
        self.garment = garment
        self.scans = scans
        _scene = State(initialValue: PublishedGarmentScene.make(for: garment))
    }

    private var personalIssues: [PublishedPreviewTarget.Issue] {
        guard let asset = scans.asset else { return [scans.hasUnreadableScan ? .invalidGeometry : .noSavedAvatar] }
        if garment.prepared != nil,
           case .unavailable(let reasons) = garment.placement(for: asset, registration: nil) {
            return reasons
        }
        if case .unavailable(let reasons) = PublishedPreviewTarget.savedScan(asset.record).admit(.tee) { return reasons }
        return [.unsupportedAvatarGeometry]
    }

    private var garmentNode: SCNNode? { scene.rootNode.childNode(withName: "published-garment", recursively: true) }
    private func inspect(_ preset: GarmentFacing) {
        facing = preset
        cameraRequest += 1
    }

    private func updateVisibility() {
        garmentNode?.isHidden = !isGarmentVisible
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                PublishedGarmentViewport(scene: scene, rear: facing == .back, request: cameraRequest)
                    .frame(height: 360)
                    .accessibilityLabel("Published garment on a nonpersonal reference body. Drag to orbit and pinch to zoom.")
                    .accessibilityIdentifier("brandGarment.scene")
                    .accessibilityValue(facing.rawValue)
                HStack {
                    Button("Front") { inspect(.front) }
                        .accessibilityIdentifier("brandGarment.front")
                    Button("Back") { inspect(.back) }
                        .accessibilityIdentifier("brandGarment.back")
                    Button("Reset view") { inspect(.front) }
                        .accessibilityIdentifier("brandGarment.reset")
                }
                .buttonStyle(.bordered)
                .accessibilityElement(children: .contain)
                Button(isGarmentVisible ? "Hide garment" : "Show garment") {
                    isGarmentVisible.toggle()
                    updateVisibility()
                }
                .accessibilityIdentifier("brandGarment.visibility")
                .accessibilityValue(isGarmentVisible ? "visible" : "hidden")
                Text("\(garment.brandName) · size \(garment.sizeLabel)")
                    .font(.headline)
                Text("Revision \(garment.revisionID.uuidString.prefix(8)) · \(garment.referenceName)")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Visual preview — physical fit not verified.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .accessibilityIdentifier("brandGarment.previewDisclaimer")
                Text("On an authored nonpersonal reference. Personal fit is not assessed.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .accessibilityIdentifier("brandGarment.nonpersonal")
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
                        Text("Geometry \(garment.geometryID.uuidString) · geometry SHA-256 \(garment.geometrySHA256)")
                            .accessibilityIdentifier("brandGarment.packageHash")
                        Text("Surface SHA-256 \(garment.surfaceSHA256)")
                            .accessibilityIdentifier("brandGarment.surfaceHash")
                        if let prepared = garment.prepared {
                            Text("Prepared source: \(prepared.source.label) · \(prepared.source.kind)")
                                .accessibilityIdentifier("brandGarment.preparedSource")
                            Text("Material: \(prepared.materialName ?? "Unknown")")
                                .accessibilityIdentifier("brandGarment.materialName")
                            Text("High-shoulder anchor: (\(prepared.highShoulder.x.formatted()), \(prepared.highShoulder.y.formatted()), \(prepared.highShoulder.z.formatted())) m")
                                .accessibilityIdentifier("brandGarment.highShoulder")
                            Text("Source SHA-256 \(prepared.source.sha256) · tool \(prepared.source.tool) · rights \(prepared.source.rights)")
                                .accessibilityIdentifier("brandGarment.sourceProvenance")
                            Text("Package SHA-256 \(prepared.packageSHA256) · pose \(prepared.referencePoseID)")
                                .accessibilityIdentifier("brandGarment.preparedIdentity")
                            if let texture = prepared.texture {
                                Text("Texture SHA-256 \(texture.sha256)")
                                    .accessibilityIdentifier("brandGarment.textureHash")
                            }
                        }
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
        .onAppear { updateVisibility() }
    }
}

private struct PublishedGarmentViewport: UIViewRepresentable {
    let scene: SCNScene
    let rear: Bool
    let request: Int

    final class Coordinator {
        var appliedRequest: Int?
    }

    private final class Viewport: SCNView {
        private var drawnSize = CGSize.zero

        override func layoutSubviews() {
            super.layoutSubviews()
            guard !bounds.isEmpty, bounds.size != drawnSize else { return }
            drawnSize = bounds.size
            setNeedsDisplay()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = Viewport()
        view.scene = scene
        view.backgroundColor = .secondarySystemBackground
        view.autoenablesDefaultLighting = true
        view.allowsCameraControl = true
        view.defaultCameraController.inertiaEnabled = false
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        guard context.coordinator.appliedRequest != request,
              let camera = scene.rootNode.childNode(withName: "published-garment-camera", recursively: false) else { return }
        context.coordinator.appliedRequest = request
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        view.pointOfView = camera
        camera.position = SCNVector3(0, 0.9, rear ? -2.8 : 2.8)
        camera.eulerAngles = SCNVector3(0, rear ? Float.pi : 0, 0)
        view.defaultCameraController.target = SCNVector3(0, 0.9, 0)
        SCNTransaction.commit()
        view.setNeedsDisplay()
    }
}

enum PublishedGarmentScene {
    static func make(for garment: PublishedGarment) -> SCNScene {
        let scene = SCNScene()
        add(garment.reference, color: .systemGray3, name: "authored-reference", to: scene)
        add(garment.baseGarment, color: .systemGray2, name: "authored-base-garment", to: scene)
        scene.rootNode.addChildNode(makeGarmentNode(for: garment, placement: garment.placement))
        let camera = SCNCamera(); camera.zNear = 0.01; camera.zFar = 20
        let cameraNode = SCNNode(); cameraNode.name = "published-garment-camera"; cameraNode.camera = camera; cameraNode.position = SCNVector3(0, 0.9, 2.8)
        scene.rootNode.addChildNode(cameraNode)
        return scene
    }

    /// Builds the imported garment only; callers may attach it to their own personal scene.
    static func makeGarmentNode(for garment: PublishedGarment, placement: RigidGarmentPlacement) -> SCNNode {
        let preparedTexture = garment.prepared?.texture
        // Package UVs use OBJ's bottom-left convention; ImageIO-backed SceneKit textures are top-left.
        let texcoords = preparedTexture?.texcoords.map { SIMD2<Float>($0.x, 1 - $0.y) }
        let node = makeNode(garment.vertices, indices: garment.indices, color: garment.color,
                            name: "published-garment", texcoords: texcoords, image: preparedTexture?.image)
        node.simdTransform = placement.sceneTransform
        return node
    }

    private static func add(_ mesh: RendererMesh, color: UIColor, name: String, to scene: SCNScene) {
        scene.rootNode.addChildNode(makeNode(mesh.vertices, indices: mesh.indices, color: color, name: name))
    }

    private static func makeNode<Index: FixedWidthInteger>(
        _ vertices: [RendererVertex], indices: [Index], color: UIColor, name: String,
        texcoords: [SIMD2<Float>]? = nil, image: CGImage? = nil
    ) -> SCNNode {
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
        var sources = [vertexSource, normals]
        if let texcoords {
            let textureData = texcoords.withUnsafeBufferPointer { buffer in
                Data(bytes: buffer.baseAddress!, count: buffer.count * MemoryLayout<SIMD2<Float>>.stride)
            }
            sources.append(SCNGeometrySource(data: textureData, semantic: .texcoord, vectorCount: texcoords.count,
                                             usesFloatComponents: true, componentsPerVector: 2, bytesPerComponent: MemoryLayout<Float>.size,
                                             dataOffset: 0, dataStride: MemoryLayout<SIMD2<Float>>.stride))
        }
        let geometry = SCNGeometry(sources: sources, elements: [element(indices)])
        let material = SCNMaterial()
        if let image {
            material.diffuse.contents = image
        } else {
            material.diffuse.contents = color
        }
        material.lightingModel = .lambert
        material.isDoubleSided = true
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.name = name
        return node
    }

    private static func element<Index: FixedWidthInteger>(_ indices: [Index]) -> SCNGeometryElement {
        let data = indices.withUnsafeBufferPointer { buffer in
            Data(bytes: buffer.baseAddress!, count: buffer.count * MemoryLayout<Index>.size)
        }
        return SCNGeometryElement(data: data, primitiveType: .triangles, primitiveCount: indices.count / 3, bytesPerIndex: MemoryLayout<Index>.size)
    }
}
