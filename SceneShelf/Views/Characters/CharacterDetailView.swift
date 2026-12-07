import SwiftUI
import SwiftData

/// Safe loader so deleting an open character does not access a deleted SwiftData model.
struct CharacterDetailLoaderView: View {
    let characterID: UUID
    @Query private var matchingCharacters: [StoryCharacter]

    init(characterID: UUID) {
        self.characterID = characterID
        _matchingCharacters = Query(filter: #Predicate<StoryCharacter> { $0.id == characterID })
    }

    var body: some View {
        if let character = matchingCharacters.first, character.modelContext != nil {
            CharacterDetailView(character: character)
        } else {
            EmptyView()
        }
    }
}

/// Detail view for a character: consistent description, reference images and linked scenes.
struct CharacterDetailView: View {
    let character: StoryCharacter
    var onDeleted: (() -> Void)?

    @Environment(AppNavigation.self) private var navigation
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var isEditing = false
    @State private var characterToDelete: StoryCharacter?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                headerCard
                detailsGrid
                ReferenceImagesSection(
                    project: character.project,
                    assets: character.referenceAssets,
                    onAddFiles: addReferenceFiles,
                    onLinkExisting: linkExistingAssets,
                    onRelink: relinkAsset,
                    onUnlink: unlinkAsset
                )
                LinkedScenesSection(
                    scenes: character.scenes,
                    emptyMessage: "Not assigned to any scenes yet. You can assign characters per scene in the Scene Manager (Phase 4)."
                )
            }
            .padding(.horizontal, Spacing.xxl)
            .padding(.vertical, Spacing.xl)
            .frame(maxWidth: 1040, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle(character.name)
        .navigationSubtitle(character.project?.name ?? "Character")
        .toolbar {
            ToolbarItemGroup {
                Button("Edit Character…", systemImage: "pencil") {
                    isEditing = true
                }
                Button("Delete Character…", systemImage: "trash", role: .destructive) {
                    characterToDelete = character
                }
            }
        }
        .sheet(isPresented: $isEditing) {
            CharacterEditorSheet(mode: .edit(character))
        }
        .deleteCharacterConfirmation(character: $characterToDelete) { deleted in
            if navigation.selectedCharacterID == deleted.id {
                navigation.selectedCharacterID = nil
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
                id: character.id,
                monogram: character.monogram,
                primaryAsset: character.referenceAssets.first,
                fallbackSymbol: "person"
            )
            .frame(width: 148, height: 148)
            .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.large, style: .continuous)
                    .strokeBorder(Palette.separator, lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(spacing: Spacing.s) {
                    if let project = character.project {
                        Button {
                            navigation.openProject(project)
                        } label: {
                            Label(project.name, systemImage: "folder")
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Label("Consistent across scenes", systemImage: "lock.shield")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text(character.name)
                    .font(.system(size: 26, weight: .semibold))
                    .textSelection(.enabled)

                HStack(spacing: Spacing.l) {
                    Label("Created \(character.createdAt.formatted(date: .abbreviated, time: .omitted))", systemImage: "calendar")
                    Label("\(character.referenceAssets.count) reference \(character.referenceAssets.count == 1 ? "image" : "images")", systemImage: "photo")
                    Label("\(character.scenes.count) \(character.scenes.count == 1 ? "scene" : "scenes")", systemImage: "film.stack")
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
                    .disabled(character.project == nil)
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
                title: "Physical Appearance",
                text: character.appearance,
                emptyPlaceholder: "No physical appearance description added yet."
            )
            DetailTextCard(
                title: "Clothing",
                text: character.clothing,
                emptyPlaceholder: "No clothing description added yet."
            )
            DetailTextCard(
                title: "Personality & Additional Notes",
                text: character.notes,
                emptyPlaceholder: "No personality or additional notes added yet."
            )
        }
    }

    private func addReferenceFiles(_ urls: [URL]) {
        guard let project = character.project else { return }
        do {
            let assets = try AssetService(context: modelContext).importImageReferences(urls: urls, into: project)
            try CharacterService(context: modelContext).attachReferenceAssets(assets, to: character)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func linkExistingAssets(_ assets: [Asset]) {
        do {
            try CharacterService(context: modelContext).attachReferenceAssets(assets, to: character)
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
            try CharacterService(context: modelContext).detachReferenceAsset(asset, from: character)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
