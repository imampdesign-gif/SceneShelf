import SwiftUI
import SwiftData

/// Asset Manager workspace: file-reference browser for images, video and audio,
/// with missing-file verification, relinking and media preview.
struct AssetsWorkspaceView: View {
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.modelContext) private var modelContext
    @Query private var assets: [Asset]
    @Query(sort: \Project.name) private var projects: [Project]

    @State private var searchText = ""
    @State private var projectFilterID: UUID?
    @State private var kindFilter: AssetKind?
    @State private var availabilityFilter: AssetAvailabilityFilter = .all
    @State private var sortOrder: AssetSortOrder = .newest
    @State private var isImporting = false
    @State private var assetToDelete: Asset?
    @State private var errorMessage: String?

    private let columns = [GridItem(.adaptive(minimum: 210, maximum: 300), spacing: Spacing.l)]

    private var missingCount: Int {
        assets.filter(\.isMissing).count
    }

    var body: some View {
        @Bindable var navigation = navigation
        let filter = AssetListFilter(
            searchText: searchText,
            projectID: projectFilterID,
            kind: kindFilter,
            availability: availabilityFilter,
            sortOrder: sortOrder
        )
        let visibleAssets = filter.apply(to: assets)

        NavigationStack {
            Group {
                if projects.isEmpty {
                    ContentUnavailableView {
                        Label("Create a Project First", systemImage: "folder.badge.plus")
                    } description: {
                        Text("Asset references belong to a project. Original media files always remain in place on disk.")
                    } actions: {
                        Button("New Project") { navigation.isPresentingNewProject = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else if assets.isEmpty {
                    ContentUnavailableView {
                        Label("No Linked Assets Yet", systemImage: "photo.on.rectangle.angled")
                    } description: {
                        Text("Import references to images, videos or audio files. SceneShelf never moves, renames or copies your originals.")
                    } actions: {
                        Button("Import Files…") { isImporting = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else if visibleAssets.isEmpty {
                    ContentUnavailableView {
                        Label("No Matching Assets", systemImage: "magnifyingglass")
                    } description: {
                        Text("Try adjusting your search or filter criteria.")
                    } actions: {
                        Button("Clear Filters") {
                            searchText = ""
                            projectFilterID = nil
                            kindFilter = nil
                            availabilityFilter = .all
                        }
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Spacing.l) {
                            if missingCount > 0 {
                                missingBanner
                            }
                            LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.l) {
                                ForEach(visibleAssets) { asset in
                                    AssetCard(
                                        asset: asset,
                                        showProjectName: projectFilterID == nil,
                                        onOpen: { navigation.selectedAssetID = asset.id },
                                        onRelink: { relink(asset) },
                                        onDelete: { assetToDelete = asset }
                                    )
                                }
                            }
                        }
                        .padding(Spacing.xl)
                    }
                }
            }
            .navigationTitle("Assets")
            .navigationSubtitle(subtitle(visible: visibleAssets.count))
            .searchable(text: $searchText, placement: .toolbar, prompt: "Search filename, path or linked items")
            .toolbar {
                ToolbarItem {
                    filterMenu
                }
                ToolbarItem {
                    Button("Verify Files", systemImage: "checkmark.shield", action: verifyAll)
                        .disabled(assets.isEmpty)
                        .help("Check that all referenced files are still available")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isImporting = true
                    } label: {
                        Label("Import Files…", systemImage: "plus")
                    }
                    .disabled(projects.isEmpty)
                    .help("Reference images, video or audio files")
                }
            }
            .navigationDestination(item: $navigation.selectedAssetID) { assetID in
                AssetDetailLoaderView(assetID: assetID)
            }
            .sheet(isPresented: $isImporting) {
                AssetImportSheet(preselectedProject: selectedFilterProject)
            }
            .deleteAssetConfirmation(asset: $assetToDelete) { deleted in
                if navigation.selectedAssetID == deleted.id {
                    navigation.selectedAssetID = nil
                }
            }
            .alert(
                "Asset Action Failed",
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
    }

    private var missingBanner: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(missingCount) referenced \(missingCount == 1 ? "file is" : "files are") missing")
                    .font(.callout.weight(.semibold))
                Text("Open any missing asset or right-click it to relink without losing scene, character or location connections.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Show Missing") {
                availabilityFilter = .missing
            }
        }
        .padding(Spacing.m)
        .cardSurface(cornerRadius: Radius.medium)
    }

    private var selectedFilterProject: Project? {
        guard let projectFilterID else { return nil }
        return projects.first { $0.id == projectFilterID }
    }

    private var filterMenu: some View {
        let hasActiveFilter = projectFilterID != nil || kindFilter != nil || availabilityFilter != .all
        return Menu {
            Picker("Sort By", selection: $sortOrder) {
                ForEach(AssetSortOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }
            .pickerStyle(.inline)

            Picker("Type", selection: $kindFilter) {
                Text("All Types").tag(AssetKind?.none)
                ForEach(AssetKind.allCases) { item in
                    Label(item.title, systemImage: item.symbolName).tag(AssetKind?.some(item))
                }
            }
            .pickerStyle(.inline)

            Picker("Availability", selection: $availabilityFilter) {
                ForEach(AssetAvailabilityFilter.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.inline)

            Picker("Project", selection: $projectFilterID) {
                Text("All Projects").tag(UUID?.none)
                ForEach(projects) { project in
                    Text(project.name).tag(UUID?.some(project.id))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Filter & Sort", systemImage: hasActiveFilter
                  ? "line.3.horizontal.decrease.circle.fill"
                  : "line.3.horizontal.decrease.circle")
        }
        .help("Filter and sort assets")
    }

    private func verifyAll() {
        do {
            try AssetService(context: modelContext).verifyAssets(assets)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func relink(_ asset: Asset) {
        guard let url = SecurityBookmarkService.pickMediaURLs(
            title: "Relink “\(asset.fileName)”",
            allowMultiple: false
        ).first else { return }

        do {
            try AssetService(context: modelContext).relinkAsset(asset, to: url)
            ThumbnailService.shared.invalidate(for: asset.id)
            CoverImageCache.shared.invalidate(for: asset.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func subtitle(visible: Int) -> String {
        if visible == assets.count {
            return "\(assets.count) \(assets.count == 1 ? "asset" : "assets")"
        }
        return "\(visible) of \(assets.count) assets"
    }
}
