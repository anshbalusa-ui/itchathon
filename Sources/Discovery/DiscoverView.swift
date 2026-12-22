import SwiftUI
import UniformTypeIdentifiers

private extension UTType {
    static let discoveryPublication = UTType(exportedAs: "app.onyou.discovery-publication", conformingTo: .json)
}

struct DiscoverView: View {
    let store: BrandGarmentStore
    let scans: AvatarScanStore
    @State private var scene = DiscoveryScene()
    @State private var selectedID: UUID?
    @State private var savedOnly = false
    @State private var importing = false
    @State private var details = false
    @State private var presentedKey: PresentationKey?
    @State private var presentedGarment: PublishedGarment?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var listings: [DiscoveryListing] {
        store.discoveryListings.filter { savedOnly ? store.savedDiscoveryIDs.contains($0.id) : !$0.isWithdrawn }
    }
    private var selected: DiscoveryListing? {
        listings.first(where: { $0.id == selectedID }) ?? listings.first
    }
    private struct PresentationKey: Equatable {
        let id: UUID
        let revision: Int
        let assetID: UUID?
    }
    private var selectionKey: PresentationKey? {
        selected.map { .init(id: $0.id, revision: $0.revision, assetID: store.discoveryAssetID(for: $0.id)) }
    }
    private var loading: Bool { presentedKey != selectionKey }
    private var position: Int { listings.firstIndex(where: { $0.id == selected?.id }) ?? 0 }

    var body: some View {
        GeometryReader { geometry in
            let compact = dynamicTypeSize.isAccessibilitySize || geometry.size.height < 480
            VStack(spacing: 0) {
                header(showSummary: !compact)
                if let selected {
                    let height = compact ? max(180, min(300, geometry.size.height * 0.4))
                        : max(210, min(geometry.size.height * 0.49, 460))
                    product(selected, height: height, compact: compact)
                } else {
                    empty
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
        }
        .navigationTitle("Discover")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Import listing", systemImage: "square.and.arrow.down") { importing = true }
                    .accessibilityIdentifier("discover.import")
                    .disabled(store.isImporting)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.discoveryPublication], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { Task { await store.importPackage(at: url) } }
            case .failure(let error):
                let failure = error as NSError
                if failure.domain != NSCocoaErrorDomain || failure.code != NSUserCancelledError { store.error = error.localizedDescription }
            }
        }
        .alert("Discovery", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK", role: .cancel) { store.error = nil }
        } message: { Text(store.error ?? "") }
        .sheet(isPresented: $details) {
            if let selected {
                NavigationStack {
                    DiscoveryProductDetails(publication: selected, garment: loading ? nil : presentedGarment, scans: scans)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { details = false } } }
                }
            }
        }
        .task(id: selectionKey) {
            let key = selectionKey
            guard let selected else {
                scene.clearGarment()
                presentedGarment = nil
                presentedKey = nil
                return
            }
            selectedID = selected.id
            presentedGarment = nil
            let garment = try? await store.discoveryGarment(for: selected)
            guard !Task.isCancelled, key == selectionKey else { return }
            scene.present(garment)
            presentedGarment = garment
            presentedKey = key
        }
    }

    private func header(showSummary: Bool) -> some View {
        VStack(spacing: 10) {
            if showSummary {
                HStack {
                    Label("YOUR LOCAL EDIT", systemImage: "sparkles")
                        .font(.caption2.weight(.semibold)).tracking(1.5)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(listings.count) \(listings.count == 1 ? "listing" : "listings")")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Picker("Discovery collection", selection: $savedOnly) {
                Text("Explore").tag(false)
                Text("Saved").tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("discover.collection")
            if store.isImporting {
                ProgressView("Verifying publication…").font(.caption)
                    .accessibilityIdentifier("discover.loading")
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    private var empty: some View {
        ContentUnavailableView {
            Label(savedOnly ? "Your edit starts here" : "A new way to discover", systemImage: savedOnly ? "bookmark" : "tshirt")
        } description: {
            Text(savedOnly ? "Save pieces you want to revisit. Your collection stays on this iPhone." : "Import an approved On You Studio listing to explore its actual garment in 3D. No personal scan is required.")
        } actions: {
            if savedOnly {
                Button("Explore garments") { savedOnly = false }
            } else {
                Button("Import a Studio listing") { importing = true }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("discover.emptyImport")
                Text("Local files only · No account or upload")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("discover.empty")
    }

    private func product(_ publication: DiscoveryListing, height: CGFloat, compact: Bool) -> some View {
        VStack(spacing: 0) {
            if compact {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(spacing: 0) {
                            preview(publication, height: height, pagesOnSwipe: false)
                                .id("discover.preview.top")
                            productInfo(publication, compact: true)
                        }
                    }
                    .onChange(of: publication.id) { _, _ in reader.scrollTo("discover.preview.top", anchor: .top) }
                }
            } else {
                preview(publication, height: height, pagesOnSwipe: true)
                ScrollView { productInfo(publication, compact: false) }
                if let hint {
                    Text(hint).font(.caption2).foregroundStyle(.secondary)
                        .padding(.horizontal, 12).padding(.bottom, 4)
                        .accessibilityHidden(true)
                }
            }
            navigation(compact: compact)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: publication.id)
    }

    private func preview(_ publication: DiscoveryListing, height: CGFloat, pagesOnSwipe: Bool) -> some View {
        VStack(spacing: 0) {
            let referenceLabel = Label("Nonpersonal reference", systemImage: "figure.stand")
                .font(.caption.weight(.semibold))
                .accessibilityIdentifier("discover.reference")
            Group {
                if pagesOnSwipe {
                    HStack {
                        referenceLabel
                        Spacer()
                        Text("Fit Model A").font(.caption)
                    }
                } else {
                    referenceLabel.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 20).padding(.bottom, 8)
            .opacity(loading || scene.issue != nil ? 0 : 1)
            .accessibilityHidden(loading || scene.issue != nil)

            ZStack {
                if scene.scene != nil && scene.issue == nil {
                    let viewport = DiscoveryViewport(model: scene, onStep: pagesOnSwipe ? step : nil)
                        .opacity(loading ? 0 : 1)
                        .allowsHitTesting(!loading)
                        .accessibilityHidden(loading)
                    if pagesOnSwipe {
                        viewport.accessibilityScrollAction { edge in
                            if edge == .bottom { step(1) } else if edge == .top { step(-1) }
                        }
                    } else {
                        viewport
                    }
                }
                if loading {
                    ProgressView("Preparing garment…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let issue = scene.issue {
                    ContentUnavailableView {
                        Label(publication.isWithdrawn ? "Listing withdrawn" : scene.incompatible ? "Incompatible preview" : "Preview unavailable", systemImage: "tshirt.circle")
                    } description: {
                        Text(publication.isWithdrawn ? "This listing was withdrawn. You can remove it from Saved." : issue)
                    }
                    .accessibilityIdentifier("discover.unavailable")
                    .gesture(DragGesture(minimumDistance: 55).onEnded { drag in
                        guard abs(drag.translation.height) > abs(drag.translation.width) * 1.25 else { return }
                        step(drag.translation.height < 0 ? 1 : -1)
                    }, including: pagesOnSwipe ? .all : .none)
                }
            }
            .frame(height: height)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .padding(.horizontal, 12)
        }
    }

    private func productInfo(_ publication: DiscoveryListing, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(publication.listing.brandName).font(.caption.weight(.semibold)).textCase(.uppercase).tracking(1.2)
                        .foregroundStyle(.secondary).accessibilityIdentifier("discover.brand")
                    Text(publication.listing.productName).font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("discover.product")
                    Text("Size \(publication.listing.sizeLabel) · Published preview")
                        .font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("discover.size")
                }
                Spacer(minLength: 12)
                Button {
                    store.setDiscoverySaved(publication.id, saved: !store.savedDiscoveryIDs.contains(publication.id))
                } label: {
                    Image(systemName: store.savedDiscoveryIDs.contains(publication.id) ? "bookmark.fill" : "bookmark")
                        .font(.title3).frame(width: 48, height: 48)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: Circle())
                }
                .accessibilityLabel(store.savedDiscoveryIDs.contains(publication.id) ? "Unsave product" : "Save product")
                .accessibilityValue(store.savedDiscoveryIDs.contains(publication.id) ? "Saved" : "Not saved")
                .accessibilityIdentifier("discover.save")
            }
            if !publication.listing.description.isEmpty {
                Text(publication.listing.description).font(.subheadline).foregroundStyle(.secondary)
                    .lineLimit(compact ? nil : 2)
            }
            if compact {
                VStack(alignment: .leading, spacing: 4) { inspectionButtons(withSpacer: false) }
            } else {
                HStack(spacing: 8) { inspectionButtons(withSpacer: true) }
            }
            Text(scene.issue == nil ? "Fit Model A · Visual preview, not verified fit" : "No personal placement or fit assessment")
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("discover.disclaimer")
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
    }

    @ViewBuilder
    private func inspectionButtons(withSpacer: Bool) -> some View {
        angleButton("Front", symbol: "person", action: { scene.orbit(to: 0) })
        angleButton("Back", symbol: "person.fill", action: { scene.orbit(to: .pi) })
        angleButton("Reset", symbol: "arrow.counterclockwise", action: { scene.reset() })
        if withSpacer { Spacer(minLength: 0) }
        Button("Details", systemImage: "info.circle") { details = true }
            .font(.subheadline.weight(.medium)).accessibilityIdentifier("discover.details")
            .frame(minHeight: 44)
    }

    private var hint: String? {
        if listings.count > 1 {
            return position == listings.count - 1 ? "Swipe down for the previous piece" : "Swipe up for the next piece"
        }
        return scene.issue == nil && !loading ? "Drag to rotate · Pinch to zoom" : nil
    }

    private func angleButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: symbol).font(.caption.weight(.medium)) }
            .buttonStyle(.bordered).controlSize(.small)
            .frame(minHeight: 44)
            .disabled(scene.issue != nil || loading)
            .accessibilityIdentifier("discover.\(title.lowercased())")
    }

    private func navigation(compact: Bool) -> some View {
        HStack {
            pageButton("Previous", symbol: "chevron.up", compact: compact, direction: -1)
                .disabled(position == 0).accessibilityIdentifier("discover.previous")
            Spacer()
            Text("\(position + 1) / \(listings.count)").monospacedDigit()
                .accessibilityLabel("Product \(position + 1) of \(listings.count)")
                .accessibilityIdentifier("discover.position")
            Spacer()
            pageButton("Next", symbol: "chevron.down", compact: compact, direction: 1)
                .disabled(position + 1 >= listings.count).accessibilityIdentifier("discover.next")
        }
        .font(.caption.weight(.semibold)).frame(minHeight: 48)
        .padding(.horizontal, 20)
        .background(.bar)
    }

    private func pageButton(_ title: LocalizedStringKey, symbol: String, compact: Bool, direction: Int) -> some View {
        Button { step(direction) } label: {
            if compact {
                Label(title, systemImage: symbol).labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
            } else {
                Label(title, systemImage: symbol)
            }
        }
        .accessibilityLabel(Text(title))
    }

    private func step(_ direction: Int) {
        let next = position + direction
        guard listings.indices.contains(next) else { return }
        selectedID = listings[next].id
    }
}

private struct DiscoveryProductDetails: View {
    let publication: DiscoveryListing
    let garment: PublishedGarment?
    let scans: AvatarScanStore

    var body: some View {
        List {
            Section {
                Text(publication.listing.brandName).font(.subheadline.weight(.medium))
                Text(publication.listing.productName).font(.title2.weight(.semibold))
                Text(publication.listing.description.isEmpty ? "No product description supplied." : publication.listing.description)
            }
            Section("Published size") {
                Text(publication.listing.sizeLabel)
                Text("This file supplies this size only. A size label is not a fit recommendation or a stock guarantee.")
                    .foregroundStyle(.secondary)
            }
            Section("About the brand") {
                Text(publication.listing.brandDescription.isEmpty ? "No brand description supplied." : publication.listing.brandDescription)
                if let value = publication.listing.productURL, let url = URL(string: value) {
                    Link("Open product website", destination: url)
                    Text("Opens the publisher's website outside On You.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Preview compatibility") {
                Label("Nonpersonal reference · Fit Model A", systemImage: "figure.stand")
                Text("The published garment is not fitted to you. Body intersections may occur.")
                if let asset = scans.asset,
                   case .unavailable(let issues) = PublishedPreviewTarget.savedScan(asset.record).admit(.tee) {
                    ForEach(issues, id: \.self) { Text($0.explanation).foregroundStyle(.secondary) }
                } else {
                    Text("Personal preview requires an accepted avatar with independently verified scale, standing registration, and a high-shoulder placement frame.")
                        .foregroundStyle(.secondary)
                }
            }
            Section("Publication") {
                LabeledContent("Listing revision", value: String(publication.revision))
                LabeledContent("Status", value: publication.isWithdrawn ? "Withdrawn" : "Approved for local discovery")
                Text(publication.id.uuidString).font(.caption.monospaced())
                if let garment {
                    Text("Garment revision \(garment.revisionID.uuidString)").font(.caption)
                    Text("Surface SHA-256 \(garment.surfaceSHA256)").font(.caption.monospaced())
                }
                Text("Publisher-declared rights. Integrity checks do not authenticate a brand.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Product details").navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("discover.productDetails")
    }
}
