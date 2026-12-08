import SwiftUI
import SwiftData
import AppKit
import UniformTypeIdentifiers

/// Safe loader so removing an open asset reference does not access a deleted SwiftData model.
struct AssetDetailLoaderView: View {
    let assetID: UUID
    @Query private var matchingAssets: [Asset]

    init(assetID: UUID) {
        self.assetID = assetID
        _matchingAssets = Query(filter: #Predicate<Asset> { $0.id == assetID })
    }

    var body: some View {
        if let asset = matchingAssets.first, asset.modelContext != nil {
            AssetDetailView(asset: asset)
        } else {
            EmptyView()
        }
    }
}

/// Detail workspace for a referenced media `Asset`: preview, metadata, missing/relink
/// controls and links to scenes, characters and locations in the same project.
struct AssetDetailView: View {
    let asset: Asset

    @Environment(AppNavigation.self) private var navigation
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var assetToDelete: Asset?
    @State private var errorMessage: String?

    private var projectScenes: [StoryScene] {
        guard let project = asset.project else { return [] }
        return SceneService.orderedScenes(in: project)
    }

    private var projectCharacters: [StoryCharacter] {
        (asset.project?.characters ?? []).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private var projectLocations: [StoryLocation] {
        (asset.project?.locations ?? []).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                MediaPreviewView(asset: asset, onRelink: relink)
                    .frame(height: 360)

                metadataSection
                connectionsSection
            }
            .padding(.horizontal, Spacing.xxl)
            .padding(.vertical, Spacing.xl)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle(asset.fileName)
        .navigationSubtitle("\(asset.kind.title) · \(DisplayText.formattedFileSize(asset.fileSize))")
        .toolbar {
            ToolbarItemGroup {
                Button("Verify File", systemImage: "checkmark.shield", action: verifySingle)
                Button(asset.isMissing ? "Relink File…" : "Relink…", systemImage: "link", action: relink)
                Button("Remove Reference…", systemImage: "trash", role: .destructive) {
                    assetToDelete = asset
                }
            }
        }
        .deleteAssetConfirmation(asset: $assetToDelete) { deleted in
            if navigation.selectedAssetID == deleted.id {
                navigation.selectedAssetID = nil
            }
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

    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "File Reference") {
                if let project = asset.project {
                    Button {
                        navigation.openProject(project)
                    } label: {
                        Label(project.name, systemImage: "folder")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            VStack(alignment: .leading, spacing: Spacing.s) {
                metadataRow("Filename", value: asset.fileName)
                Divider()
                metadataRow("Type", value: asset.fileExtension.isEmpty ? asset.kind.title : "\(asset.kind.title) (.\(asset.fileExtension.uppercased()))")
                Divider()
                metadataRow("Size", value: DisplayText.formattedFileSize(asset.fileSize))
                Divider()
                HStack {
                    Text("Status")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(width: 130, alignment: .leading)
                    if asset.isMissing {
                        Label("Missing — original file could not be accessed", systemImage: "exclamationmark.triangle.fill")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.orange)
                    } else {
                        Label("Available in place", systemImage: "checkmark.circle.fill")
                            .font(.callout)
                            .foregroundStyle(.green)
                    }
                    Spacer()
                    Button(asset.isMissing ? "Relink Missing File…" : "Relink…", action: relink)
                }
                if !asset.lastKnownPath.isEmpty {
                    Divider()
                    HStack(alignment: .top) {
                        Text("Original Path")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .frame(width: 130, alignment: .leading)
                        Text(asset.lastKnownPath)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Spacer()
                        if !asset.isMissing {
                            Button("Reveal in Finder", action: revealInFinder)
                                .font(.caption)
                        }
                    }
                }
                if let verifiedAt = asset.lastVerifiedAt {
                    Divider()
                    metadataRow("Last Verified", value: verifiedAt.formatted(date: .abbreviated, time: .shortened))
                }
            }
            .padding(Spacing.m)
            .cardSurface()
        }
    }

    private func metadataRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: 130, alignment: .leading)
            Text(value)
                .font(.callout)
                .textSelection(.enabled)
            Spacer()
        }
    }

    private var connectionsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "Project Connections", subtitle: "Link this asset without duplicating files")

            VStack(alignment: .leading, spacing: Spacing.m) {
                sceneLinksBlock(title: "Reference for Scenes", role: .reference, linkedScenes: asset.referencedByScenes)
                Divider()
                sceneLinksBlock(title: "Generated for Scenes", role: .generated, linkedScenes: asset.generatedForScenes)

                if asset.kind == .image {
                    Divider()
                    characterLinksBlock
                    Divider()
                    locationLinksBlock
                }
            }
            .padding(Spacing.m)
            .cardSurface()
        }
    }

    private func sceneLinksBlock(title: String, role: SceneAssetRole, linkedScenes: [StoryScene]) -> some View {
        let linkedIDs = Set(linkedScenes.map(\.id))
        let available = projectScenes.filter { !linkedIDs.contains($0.id) }

        return VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text(title)
                    .font(.callout.weight(.semibold))
                Spacer()
                if !available.isEmpty {
                    Menu("Link Scene…") {
                        ForEach(available) { scene in
                            Button("Scene \(scene.sceneNumber): \(scene.title)") {
                                attachToScene(scene, role: role)
                            }
                        }
                    }
                }
            }

            if linkedScenes.isEmpty {
                Text("Not linked to any scenes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(linkedScenes.sorted { $0.orderIndex < $1.orderIndex }) { scene in
                    HStack {
                        Button("Scene \(scene.sceneNumber): \(scene.title)") {
                            navigation.openScene(scene)
                        }
                        .buttonStyle(.link)
                        Spacer()
                        Button("Unlink", role: .destructive) {
                            detachFromScene(scene, role: role)
                        }
                        .font(.caption)
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
    }

    private var characterLinksBlock: some View {
        let linkedIDs = Set(asset.referencedByCharacters.map(\.id))
        let available = projectCharacters.filter { !linkedIDs.contains($0.id) }

        return VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text("Character References")
                    .font(.callout.weight(.semibold))
                Spacer()
                if !available.isEmpty {
                    Menu("Link Character…") {
                        ForEach(available) { character in
                            Button(character.name) {
                                attachToCharacter(character)
                            }
                        }
                    }
                }
            }

            if asset.referencedByCharacters.isEmpty {
                Text("Not linked to any characters.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(asset.referencedByCharacters.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { character in
                    HStack {
                        Button(character.name) {
                            navigation.openCharacter(character)
                        }
                        .buttonStyle(.link)
                        Spacer()
                        Button("Unlink", role: .destructive) {
                            detachFromCharacter(character)
                        }
                        .font(.caption)
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
    }

    private var locationLinksBlock: some View {
        let linkedIDs = Set(asset.referencedByLocations.map(\.id))
        let available = projectLocations.filter { !linkedIDs.contains($0.id) }

        return VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text("Location References")
                    .font(.callout.weight(.semibold))
                Spacer()
                if !available.isEmpty {
                    Menu("Link Location…") {
                        ForEach(available) { location in
                            Button(location.name) {
                                attachToLocation(location)
                            }
                        }
                    }
                }
            }

            if asset.referencedByLocations.isEmpty {
                Text("Not linked to any locations.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(asset.referencedByLocations.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { location in
                    HStack {
                        Button(location.name) {
                            navigation.openLocation(location)
                        }
                        .buttonStyle(.link)
                        Spacer()
                        Button("Unlink", role: .destructive) {
                            detachFromLocation(location)
                        }
                        .font(.caption)
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
    }

    private func verifySingle() {
        do {
            try AssetService(context: modelContext).verifyAssets([asset])
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func relink() {
        let types: [UTType] = switch asset.kind {
        case .image: [.image]
        case .video: [.movie, .video]
        case .audio: [.audio]
        }
        guard let url = SecurityBookmarkService.pickMediaURLs(
            title: "Relink “\(asset.fileName)”",
            contentTypes: types,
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

    private func revealInFinder() {
        guard let bookmarkData = asset.bookmarkData,
              case .resolved(let url, _) = SecurityBookmarkService.resolveBookmark(bookmarkData) else {
            return
        }
        SecurityBookmarkService.withSecurityScopedAccess(to: url) { accessedURL in
            NSWorkspace.shared.activateFileViewerSelecting([accessedURL])
        }
    }

    private func attachToScene(_ scene: StoryScene, role: SceneAssetRole) {
        do {
            try SceneService(context: modelContext).attachAssets([asset], to: scene, role: role)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func detachFromScene(_ scene: StoryScene, role: SceneAssetRole) {
        do {
            try SceneService(context: modelContext).detachAsset(asset, from: scene, role: role)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func attachToCharacter(_ character: StoryCharacter) {
        do {
            try CharacterService(context: modelContext).attachReferenceAssets([asset], to: character)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func detachFromCharacter(_ character: StoryCharacter) {
        do {
            try CharacterService(context: modelContext).detachReferenceAsset(asset, from: character)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func attachToLocation(_ location: StoryLocation) {
        do {
            try LocationService(context: modelContext).attachReferenceAssets([asset], to: location)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func detachFromLocation(_ location: StoryLocation) {
        do {
            try LocationService(context: modelContext).detachReferenceAsset(asset, from: location)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
