import SwiftUI
import SwiftData
import AppKit

/// Safe loader so deleting an open scene does not access a deleted SwiftData model.
struct SceneDetailLoaderView: View {
    let sceneID: UUID
    @Query private var matchingScenes: [StoryScene]

    init(sceneID: UUID) {
        self.sceneID = sceneID
        _matchingScenes = Query(filter: #Predicate<StoryScene> { $0.id == sceneID })
    }

    var body: some View {
        if let scene = matchingScenes.first, scene.modelContext != nil {
            SceneDetailView(scene: scene)
        } else {
            EmptyView()
        }
    }
}

/// Detail workspace for a single `StoryScene`.
struct SceneDetailView: View {
    let scene: StoryScene

    @Environment(AppNavigation.self) private var navigation
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var isEditing = false
    @State private var sceneToDelete: StoryScene?
    @State private var previewAsset: Asset?
    @State private var errorMessage: String?

    private var orderedProjectScenes: [StoryScene] {
        guard let project = scene.project else { return [scene] }
        return SceneService.orderedScenes(in: project)
    }

    private var scenePositionIndex: Int? {
        orderedProjectScenes.firstIndex(where: { $0.id == scene.id })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                headerCard
                narrativeSection
                castAndLocationSection
                promptsSection
                sceneAssetsSection(
                    title: "Reference Assets",
                    role: .reference,
                    assets: scene.referenceAssets,
                    emptyText: "No reference assets linked yet."
                )
                sceneAssetsSection(
                    title: "Generated Assets",
                    role: .generated,
                    assets: scene.generatedAssets,
                    emptyText: "No generated outputs linked yet."
                )
            }
            .padding(.horizontal, Spacing.xxl)
            .padding(.vertical, Spacing.xl)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle("Scene \(scene.sceneNumber): \(scene.title)")
        .navigationSubtitle(scene.project?.name ?? "Scene")
        .toolbar {
            ToolbarItemGroup {
                statusMenu
                Button("Move Earlier", systemImage: "arrow.up") { move(by: -1) }
                    .disabled((scenePositionIndex ?? 0) == 0)
                    .help("Move scene earlier")
                Button("Move Later", systemImage: "arrow.down") { move(by: 1) }
                    .disabled((scenePositionIndex ?? 0) >= orderedProjectScenes.count - 1)
                    .help("Move scene later")
                Button("Duplicate", systemImage: "plus.square.on.square", action: duplicate)
                    .help("Duplicate scene")
                Button("Edit Scene…", systemImage: "pencil") { isEditing = true }
                Button("Delete Scene…", systemImage: "trash", role: .destructive) { sceneToDelete = scene }
            }
        }
        .sheet(isPresented: $isEditing) {
            SceneEditorSheet(mode: .edit(scene))
        }
        .sheet(item: $previewAsset) { asset in
            ReferenceImagePreviewSheet(asset: asset)
        }
        .deleteSceneConfirmation(scene: $sceneToDelete) { deleted in
            if navigation.selectedSceneID == deleted.id {
                navigation.selectedSceneID = nil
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

    private var headerCard: some View {
        HStack(alignment: .top, spacing: Spacing.xl) {
            SceneThumbnailView(scene: scene, maxPixelSize: 720)
                .frame(width: 224, height: 126)
                .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.large, style: .continuous)
                        .strokeBorder(Palette.separator, lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(spacing: Spacing.s) {
                    Text("Scene \(scene.sceneNumber)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.quaternary, in: Capsule())

                    SceneStatusBadge(status: scene.status)

                    if scene.durationSeconds > 0 {
                        Label(SceneDurationFormatter.format(scene.durationSeconds), systemImage: "clock")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let project = scene.project {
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

                Text(scene.title)
                    .font(.system(size: 26, weight: .semibold))
                    .textSelection(.enabled)

                HStack(spacing: Spacing.s) {
                    Button("Edit Scene…") { isEditing = true }
                    Button("Duplicate", action: duplicate)
                }
                .padding(.top, Spacing.xxs)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
        .cardSurface()
    }

    private var narrativeSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            DetailTextCard(
                title: "Scene Description",
                text: scene.summary,
                emptyPlaceholder: "No scene description added yet."
            )
            DetailTextCard(
                title: "Action / Movement",
                text: scene.action,
                emptyPlaceholder: "No camera motion or action notes added yet."
            )
        }
    }

    private var castAndLocationSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "Cast & Location")

            if let location = scene.location {
                HStack(spacing: Spacing.m) {
                    StoryElementThumbnail(
                        id: location.id,
                        monogram: location.monogram,
                        primaryAsset: location.referenceAssets.first,
                        fallbackSymbol: "map"
                    )
                    .frame(width: 64, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Location: \(location.name)")
                            .font(.callout.weight(.semibold))
                        if !location.lighting.isEmpty || !location.environment.isEmpty {
                            Text([location.environment, location.lighting].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    Spacer()
                    Button("Open Location") {
                        navigation.openLocation(location)
                    }
                }
                .padding(Spacing.m)
                .cardSurface()
            } else {
                Text("No location assigned. Edit the scene to assign a reusable location.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface()
            }

            if scene.characters.isEmpty {
                Text("No characters assigned. Edit the scene to assign characters from this project.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: Spacing.m)], alignment: .leading, spacing: Spacing.m) {
                    ForEach(scene.characters.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { character in
                        HStack(alignment: .top, spacing: Spacing.m) {
                            StoryElementThumbnail(
                                id: character.id,
                                monogram: character.monogram,
                                primaryAsset: character.referenceAssets.first,
                                fallbackSymbol: "person"
                            )
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))

                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(character.name)
                                        .font(.callout.weight(.semibold))
                                    Spacer()
                                    Button("Open") {
                                        navigation.openCharacter(character)
                                    }
                                    .font(.caption)
                                    .buttonStyle(.link)
                                }
                                if !character.appearance.isEmpty {
                                    Text(character.appearance)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                if !character.clothing.isEmpty {
                                    Text("Clothing: \(character.clothing)")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .padding(Spacing.m)
                        .cardSurface()
                    }
                }
            }
        }
    }

    private var promptsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "Prompts", subtitle: "Linked to this scene")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: Spacing.m)], alignment: .leading, spacing: Spacing.m) {
                ForEach(PromptType.allCases) { type in
                    let existing = SceneService.prompt(of: type, in: scene)
                    PromptPreviewCard(
                        type: type,
                        text: existing?.text ?? "",
                        onOpenInManager: { openPromptInManager(type: type, existing: existing) }
                    )
                }
            }
        }
    }

    private func sceneAssetsSection(
        title: String,
        role: SceneAssetRole,
        assets: [Asset],
        emptyText: String
    ) -> some View {
        let projectAssets = (scene.project?.assets ?? []).filter { asset in
            !assets.contains(where: { $0.id == asset.id })
        }.sorted { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }

        return VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(
                title: title,
                subtitle: assets.isEmpty ? nil : "\(assets.count)"
            ) {
                HStack(spacing: Spacing.s) {
                    if !projectAssets.isEmpty {
                        Menu("Link Existing") {
                            ForEach(projectAssets) { asset in
                                Button(asset.fileName) {
                                    attachExisting([asset], role: role)
                                }
                            }
                        }
                    }
                    Button {
                        let urls = SecurityBookmarkService.pickMediaURLs(title: "Add \(title)")
                        if !urls.isEmpty {
                            addMedia(urls, role: role)
                        }
                    } label: {
                        Label("Add Files…", systemImage: "plus")
                    }
                    .disabled(scene.project == nil)
                }
            }

            if assets.isEmpty {
                HStack {
                    Text(emptyText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Add Files…") {
                        let urls = SecurityBookmarkService.pickMediaURLs(title: "Add \(title)")
                        if !urls.isEmpty {
                            addMedia(urls, role: role)
                        }
                    }
                    .disabled(scene.project == nil)
                }
                .padding(Spacing.m)
                .cardSurface()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180, maximum: 230), spacing: Spacing.m)], alignment: .leading, spacing: Spacing.m) {
                    ForEach(assets) { asset in
                        SceneAssetCard(
                            asset: asset,
                            onPreview: {
                                if asset.kind == .image { previewAsset = asset }
                            },
                            onRelink: {
                                if let url = SecurityBookmarkService.pickMediaURLs(
                                    title: "Relink “\(asset.fileName)”",
                                    allowMultiple: false
                                ).first {
                                    relinkAsset(asset, to: url)
                                }
                            },
                            onRemove: {
                                detach(asset, role: role)
                            }
                        )
                    }
                }
            }
        }
    }

    private var statusMenu: some View {
        Menu {
            ForEach(SceneStatus.allCases) { item in
                Button {
                    changeStatus(item)
                } label: {
                    if scene.status == item {
                        Label(item.title, systemImage: "checkmark")
                    } else {
                        Label(item.title, systemImage: item.symbolName)
                    }
                }
            }
        } label: {
            Label(scene.status.title, systemImage: scene.status.symbolName)
        }
    }

    private func changeStatus(_ status: SceneStatus) {
        do {
            try SceneService(context: modelContext).updateStatus(scene, to: status)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func move(by offset: Int) {
        do {
            try SceneService(context: modelContext).moveScene(scene, by: offset)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func duplicate() {
        do {
            let copy = try SceneService(context: modelContext).duplicateScene(scene)
            if navigation.selectedSceneID != nil {
                navigation.selectedSceneID = copy.id
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func addMedia(_ urls: [URL], role: SceneAssetRole) {
        guard let project = scene.project else { return }
        do {
            let imported = try AssetService(context: modelContext).importMediaReferences(urls: urls, into: project)
            try SceneService(context: modelContext).attachAssets(imported, to: scene, role: role)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func attachExisting(_ assets: [Asset], role: SceneAssetRole) {
        do {
            try SceneService(context: modelContext).attachAssets(assets, to: scene, role: role)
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

    private func openPromptInManager(type: PromptType, existing: Prompt?) {
        if let existing {
            navigation.openPrompt(existing)
            return
        }
        guard let project = scene.project else { return }
        do {
            let created = try PromptService(context: modelContext).createPrompt(
                in: project,
                scene: scene,
                title: "\(scene.title) — \(type.title)",
                type: type,
                text: ""
            )
            navigation.openPrompt(created)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func detach(_ asset: Asset, role: SceneAssetRole) {
        do {
            try SceneService(context: modelContext).detachAsset(asset, from: scene, role: role)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct PromptPreviewCard: View {
    let type: PromptType
    let text: String
    let onOpenInManager: () -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Label(type.title, systemImage: type.symbolName)
                    .font(.callout.weight(.semibold))
                Spacer()
                if !text.isEmpty {
                    Text("\(text.count) chars")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                    Button {
                        ClipboardHelper.copy(text)
                        copied = true
                        Task {
                            try? await Task.sleep(for: .seconds(1.4))
                            copied = false
                        }
                    } label: {
                        Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
                Button("Edit", action: onOpenInManager)
                    .font(.caption)
                    .buttonStyle(.link)
            }

            if text.isEmpty {
                Text("Not set — edit scene to add.")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            } else {
                Text(text)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}

private struct SceneAssetCard: View {
    let asset: Asset
    let onPreview: () -> Void
    let onRelink: () -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onPreview) {
                Group {
                    if asset.kind == .image {
                        AssetImageThumbnail(asset: asset, maxPixelSize: 480)
                    } else {
                        ZStack {
                            Rectangle().fill(Palette.separator.opacity(0.18))
                            Image(systemName: asset.isMissing ? "exclamationmark.triangle.fill" : asset.kind.symbolName)
                                .font(.system(size: 22))
                                .foregroundStyle(asset.isMissing ? .orange : .secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(16.0 / 10.0, contentMode: .fit)
            }
            .buttonStyle(.plain)

            Divider()

            VStack(alignment: .leading, spacing: 3) {
                Text(asset.fileName)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack {
                    if asset.isMissing {
                        Button("Relink…", action: onRelink)
                            .font(.caption2)
                            .buttonStyle(.link)
                    } else {
                        Text("\(asset.kind.title) · \(DisplayText.formattedFileSize(asset.fileSize))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Unlink", role: .destructive, action: onRemove)
                        .font(.caption2)
                        .buttonStyle(.borderless)
                }
            }
            .padding(Spacing.s)
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .cardSurface(cornerRadius: Radius.medium)
    }
}
