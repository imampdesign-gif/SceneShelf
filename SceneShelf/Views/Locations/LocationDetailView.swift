import SwiftUI
import SwiftData

/// Safe loader so deleting an open location does not access a deleted SwiftData model.
struct LocationDetailLoaderView: View {
    let locationID: UUID
    @Query private var matchingLocations: [StoryLocation]

    init(locationID: UUID) {
        self.locationID = locationID
        _matchingLocations = Query(filter: #Predicate<StoryLocation> { $0.id == locationID })
    }

    var body: some View {
        if let location = matchingLocations.first, location.modelContext != nil {
            LocationDetailView(location: location)
        } else {
            EmptyView()
        }
    }
}

/// Detail view for a reusable location: environment notes, lighting, references and linked scenes.
struct LocationDetailView: View {
    let location: StoryLocation
    var onDeleted: (() -> Void)?

    @Environment(AppNavigation.self) private var navigation
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var isEditing = false
    @State private var locationToDelete: StoryLocation?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                headerCard
                detailsGrid
                ReferenceImagesSection(
                    project: location.project,
                    assets: location.referenceAssets,
                    onAddFiles: addReferenceFiles,
                    onLinkExisting: linkExistingAssets,
                    onRelink: relinkAsset,
                    onUnlink: unlinkAsset
                )
                LinkedScenesSection(
                    scenes: location.scenes,
                    emptyMessage: "Not assigned to any scenes yet. You can reuse this location across scenes in the Scene Manager (Phase 4)."
                )
            }
            .padding(.horizontal, Spacing.xxl)
            .padding(.vertical, Spacing.xl)
            .frame(maxWidth: 1040, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle(location.name)
        .navigationSubtitle(location.project?.name ?? "Location")
        .toolbar {
            ToolbarItemGroup {
                Button("Edit Location…", systemImage: "pencil") {
                    isEditing = true
                }
                Button("Delete Location…", systemImage: "trash", role: .destructive) {
                    locationToDelete = location
                }
            }
        }
        .sheet(isPresented: $isEditing) {
            LocationEditorSheet(mode: .edit(location))
        }
        .deleteLocationConfirmation(location: $locationToDelete) { deleted in
            if navigation.selectedLocationID == deleted.id {
                navigation.selectedLocationID = nil
            }
            onDeleted?()
            dismiss()
        }
        .alert(
            "Action Failed",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var headerCard: some View {
        HStack(alignment: .top, spacing: Spacing.xl) {
            StoryElementThumbnail(
                id: location.id,
                monogram: location.monogram,
                primaryAsset: location.referenceAssets.first,
                fallbackSymbol: "map"
            )
            .frame(width: 210, height: 135)
            .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.large, style: .continuous)
                    .strokeBorder(Palette.separator, lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: Spacing.s) {
                if let project = location.project {
                    Button {
                        navigation.openProject(project)
                    } label: {
                        Label(project.name, systemImage: "folder")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Text(location.name)
                    .font(.system(size: 26, weight: .semibold))
                    .textSelection(.enabled)

                HStack(spacing: Spacing.l) {
                    Label("Created \(location.createdAt.formatted(date: .abbreviated, time: .omitted))", systemImage: "calendar")
                    Label("\(location.referenceAssets.count) reference \(location.referenceAssets.count == 1 ? "image" : "images")", systemImage: "photo")
                    Label("\(location.scenes.count) \(location.scenes.count == 1 ? "scene" : "scenes")", systemImage: "film.stack")
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                HStack(spacing: Spacing.s) {
                    Button("Edit Details…") { isEditing = true }
                    Button("Add Reference Images…") {
                        let urls = SecurityBookmarkService.pickImageURLs()
                        if !urls.isEmpty {
                            addReferenceFiles(urls)
                        }
                    }
                    .disabled(location.project == nil)
                }
                .padding(.top, Spacing.xxs)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
        .cardSurface()
    }

    private var detailsGrid: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            DetailTextCard(
                title: "Description",
                text: location.summary,
                emptyPlaceholder: "No location description added yet."
            )
            DetailTextCard(
                title: "Environment Details",
                text: location.environment,
                emptyPlaceholder: "No environment details added yet."
            )
            DetailTextCard(
                title: "Lighting & Atmosphere",
                text: location.lighting,
                emptyPlaceholder: "No lighting or atmosphere notes added yet."
            )
        }
    }

    private func addReferenceFiles(_ urls: [URL]) {
        guard let project = location.project else { return }
        do {
            let assets = try AssetService(context: modelContext).importImageReferences(urls: urls, into: project)
            try LocationService(context: modelContext).attachReferenceAssets(assets, to: location)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func linkExistingAssets(_ assets: [Asset]) {
        do {
            try LocationService(context: modelContext).attachReferenceAssets(assets, to: location)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func relinkAsset(_ asset: Asset, to url: URL) {
        do {
            try AssetService(context: modelContext).relinkAsset(asset, to: url)
            CoverImageCache.shared.invalidate(for: asset.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func unlinkAsset(_ asset: Asset) {
        do {
            try LocationService(context: modelContext).detachReferenceAsset(asset, from: location)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
