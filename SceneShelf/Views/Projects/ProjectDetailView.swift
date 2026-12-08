import SwiftUI
import SwiftData

/// Resolves a project ID from SwiftData before showing its workspace.
/// Returning an empty view when the project no longer exists avoids dangling-model
/// access while NavigationStack finishes popping after deletion.
struct ProjectDetailLoaderView: View {
    let projectID: UUID
    @Query private var matchingProjects: [Project]

    init(projectID: UUID) {
        self.projectID = projectID
        _matchingProjects = Query(filter: #Predicate<Project> { $0.id == projectID })
    }

    var body: some View {
        if let project = matchingProjects.first, project.modelContext != nil {
            ProjectDetailView(project: project)
        } else {
            EmptyView()
        }
    }
}

/// Detail workspace for a single production project.
struct ProjectDetailView: View {
    let project: Project

    @Environment(AppNavigation.self) private var navigation
    @Environment(\.modelContext) private var modelContext
    @AppStorage("showProjectInspector") private var isInspectorPresented = true
    @AppStorage("sceneViewMode") private var sceneViewModeRaw = SceneViewMode.storyboard.rawValue

    @State private var isEditingProject = false
    @State private var isExportingProject = false
    @State private var projectToDelete: Project?
    @State private var isCreatingScene = false
    @State private var pushedSceneID: UUID?
    @State private var isCreatingCharacter = false
    @State private var editingCharacter: StoryCharacter?
    @State private var characterToDelete: StoryCharacter?
    @State private var pushedCharacterID: UUID?
    @State private var isCreatingLocation = false
    @State private var editingLocation: StoryLocation?
    @State private var locationToDelete: StoryLocation?
    @State private var pushedLocationID: UUID?
    @State private var isCreatingPrompt = false
    @State private var isImportingAssets = false
    @State private var assetToDelete: Asset?
    @State private var pushedAssetID: UUID?
    @State private var coverState: CoverImageCache.LoadState = .none
    @State private var errorMessage: String?

    private var sceneViewMode: SceneViewMode {
        SceneViewMode(rawValue: sceneViewModeRaw) ?? .storyboard
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                heroSection
                statisticsSection
                projectScenesSection
                projectCharactersSection
                projectLocationsSection
                projectPromptsSection
                projectAssetsSection
            }
            .padding(.horizontal, Spacing.xxl)
            .padding(.vertical, Spacing.xl)
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle(project.name)
        .navigationSubtitle(project.status.title)
        .toolbar {
            ToolbarItemGroup {
                statusMenu
                Button("Edit Project…", systemImage: "pencil") {
                    isEditingProject = true
                }
                .help("Edit project details")
                Button("Export Project…", systemImage: "square.and.arrow.up") {
                    isExportingProject = true
                }
                .help("Export project as JSON, Markdown or ZIP")
                Button("Delete Project…", systemImage: "trash", role: .destructive) {
                    projectToDelete = project
                }
                .help("Delete project")
            }
            ToolbarItem {
                Button {
                    isInspectorPresented.toggle()
                } label: {
                    Label("Inspector", systemImage: "sidebar.trailing")
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .help("Toggle project inspector (⌥⌘I)")
            }
        }
        .inspector(isPresented: $isInspectorPresented) {
            ProjectInspectorView(
                project: project,
                coverState: coverState,
                onChangeStatus: changeStatus,
                onChooseCover: chooseCover,
                onRemoveCover: removeCover,
                onEdit: { isEditingProject = true },
                onExport: { isExportingProject = true },
                onDelete: { projectToDelete = project }
            )
            .inspectorColumnWidth(min: 250, ideal: 280, max: 340)
        }
        .sheet(isPresented: $isEditingProject) {
            ProjectEditorSheet(mode: .edit(project))
        }
        .sheet(isPresented: $isExportingProject) {
            ExportProjectSheet(project: project)
        }
        .sheet(isPresented: $isCreatingScene) {
            SceneEditorSheet(mode: .create(preselectedProject: project))
        }
        .sheet(isPresented: $isCreatingCharacter) {
            CharacterEditorSheet(mode: .create(preselectedProject: project))
        }
        .sheet(item: $editingCharacter) { character in
            CharacterEditorSheet(mode: .edit(character))
        }
        .sheet(isPresented: $isCreatingLocation) {
            LocationEditorSheet(mode: .create(preselectedProject: project))
        }
        .sheet(item: $editingLocation) { location in
            LocationEditorSheet(mode: .edit(location))
        }
        .sheet(isPresented: $isCreatingPrompt) {
            NewPromptSheet(preselectedProject: project) { created in
                navigation.openPrompt(created)
            }
        }
        .sheet(isPresented: $isImportingAssets) {
            AssetImportSheet(preselectedProject: project)
        }
        .navigationDestination(item: $pushedAssetID) { assetID in
            AssetDetailLoaderView(assetID: assetID)
        }
        .deleteAssetConfirmation(asset: $assetToDelete) { deleted in
            if pushedAssetID == deleted.id {
                pushedAssetID = nil
            }
        }
        .navigationDestination(item: $pushedSceneID) { sceneID in
            SceneDetailLoaderView(sceneID: sceneID)
        }
        .navigationDestination(item: $pushedCharacterID) { characterID in
            CharacterDetailLoaderView(characterID: characterID)
        }
        .navigationDestination(item: $pushedLocationID) { locationID in
            LocationDetailLoaderView(locationID: locationID)
        }
        .deleteProjectConfirmation(project: $projectToDelete) { deleting in
            if navigation.selectedProjectID == deleting.id {
                navigation.selectedProjectID = nil
            }
        }
        .deleteCharacterConfirmation(character: $characterToDelete) { deleted in
            if pushedCharacterID == deleted.id {
                pushedCharacterID = nil
            }
        }
        .deleteLocationConfirmation(location: $locationToDelete) { deleted in
            if pushedLocationID == deleted.id {
                pushedLocationID = nil
            }
        }
        .task(id: CoverTaskKey(id: project.id, bookmark: project.coverBookmarkData)) {
            await refreshCoverState()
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

    private var heroSection: some View {
        HStack(alignment: .top, spacing: Spacing.xl) {
            ProjectCoverView(project: project, showMissingBadge: true, maxPixelSize: 960)
                .frame(width: 240, height: 135)
                .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.large, style: .continuous)
                        .strokeBorder(Palette.separator, lineWidth: 1)
                )
                .contextMenu {
                    Button(coverChangeTitle, systemImage: "photo", action: chooseCover)
                    if project.coverBookmarkData != nil {
                        Button("Remove Cover", systemImage: "trash", role: .destructive, action: removeCover)
                    }
                }

            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(spacing: Spacing.s) {
                    StatusBadge(status: project.status)
                    Text("Modified \(project.modifiedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text(project.name)
                    .font(.system(size: 26, weight: .semibold))
                    .textSelection(.enabled)

                if project.summary.isEmpty {
                    Text("No description yet. Edit the project to add a logline, visual direction or production notes.")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                } else {
                    Text(project.summary)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }

                HStack(spacing: Spacing.s) {
                    Button("Edit Details…") {
                        isEditingProject = true
                    }
                    Button(coverChangeTitle, action: chooseCover)
                }
                .padding(.top, Spacing.xxs)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
        .cardSurface()
    }

    private var statisticsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "Project Overview")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: Spacing.m)], alignment: .leading, spacing: Spacing.m) {
                StatTile(title: "Scenes", value: project.scenes.count, symbolName: "film.stack", tint: .orange)
                StatTile(title: "Characters", value: project.characters.count, symbolName: "person.2", tint: .teal)
                StatTile(title: "Locations", value: project.locations.count, symbolName: "map", tint: .indigo)
                StatTile(title: "Prompts", value: project.prompts.count, symbolName: "text.quote", tint: .purple)
                StatTile(title: "Assets", value: project.assets.count, symbolName: "photo.on.rectangle.angled", tint: .pink)
            }
        }
    }

    private var projectScenesSection: some View {
        let ordered = SceneService.orderedScenes(in: project)
        return VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(
                title: "Scenes",
                subtitle: ordered.isEmpty ? nil : "\(ordered.count)"
            ) {
                HStack(spacing: Spacing.s) {
                    if !ordered.isEmpty {
                        Picker("Layout", selection: $sceneViewModeRaw) {
                            ForEach(SceneViewMode.allCases) { mode in
                                Image(systemName: mode.symbolName)
                                    .help(mode.title)
                                    .tag(mode.rawValue)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 84)
                    }
                    Button {
                        isCreatingScene = true
                    } label: {
                        Label("New Scene…", systemImage: "plus")
                    }
                }
            }

            if ordered.isEmpty {
                HStack(spacing: Spacing.m) {
                    Image(systemName: "film.stack")
                        .font(.system(size: 18))
                        .foregroundStyle(.secondary)
                    Text("No scenes in this project yet. Add scenes to build an ordered storyboard with characters, locations and prompts.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button("Add Scene…") { isCreatingScene = true }
                }
                .padding(Spacing.m)
                .cardSurface()
            } else {
                ProjectScenesCollectionView(
                    scenes: ordered,
                    viewMode: sceneViewMode,
                    canReorder: true,
                    onOpen: { pushedSceneID = $0.id }
                )
            }
        }
    }

    private var projectCharactersSection: some View {
        let sorted = project.characters.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        return VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(
                title: "Characters",
                subtitle: sorted.isEmpty ? nil : "\(sorted.count)"
            ) {
                Button {
                    isCreatingCharacter = true
                } label: {
                    Label("New Character…", systemImage: "plus")
                }
            }

            if sorted.isEmpty {
                HStack(spacing: Spacing.m) {
                    Image(systemName: "person.2")
                        .font(.system(size: 18))
                        .foregroundStyle(.secondary)
                    Text("No characters in this project yet. Add characters once to keep their look consistent across scenes.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button("Add Character…") { isCreatingCharacter = true }
                }
                .padding(Spacing.m)
                .cardSurface()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 300), spacing: Spacing.m)], alignment: .leading, spacing: Spacing.m) {
                    ForEach(sorted) { character in
                        CharacterCard(
                            character: character,
                            showProjectName: false,
                            onOpen: { pushedCharacterID = character.id },
                            onEdit: { editingCharacter = character },
                            onDelete: { characterToDelete = character }
                        )
                    }
                }
            }
        }
    }

    private var projectLocationsSection: some View {
        let sorted = project.locations.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        return VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(
                title: "Locations",
                subtitle: sorted.isEmpty ? nil : "\(sorted.count)"
            ) {
                Button {
                    isCreatingLocation = true
                } label: {
                    Label("New Location…", systemImage: "plus")
                }
            }

            if sorted.isEmpty {
                HStack(spacing: Spacing.m) {
                    Image(systemName: "map")
                        .font(.system(size: 18))
                        .foregroundStyle(.secondary)
                    Text("No locations in this project yet. Add reusable settings with environment and lighting notes.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button("Add Location…") { isCreatingLocation = true }
                }
                .padding(Spacing.m)
                .cardSurface()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 300), spacing: Spacing.m)], alignment: .leading, spacing: Spacing.m) {
                    ForEach(sorted) { location in
                        LocationCard(
                            location: location,
                            showProjectName: false,
                            onOpen: { pushedLocationID = location.id },
                            onEdit: { editingLocation = location },
                            onDelete: { locationToDelete = location }
                        )
                    }
                }
            }
        }
    }

    private var projectPromptsSection: some View {
        let sorted = project.prompts.sorted { $0.modifiedAt > $1.modifiedAt }
        return VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(
                title: "Prompts",
                subtitle: sorted.isEmpty ? nil : "\(sorted.count)"
            ) {
                Button {
                    isCreatingPrompt = true
                } label: {
                    Label("New Prompt…", systemImage: "plus")
                }
            }

            if sorted.isEmpty {
                HStack(spacing: Spacing.m) {
                    Image(systemName: "text.quote")
                        .font(.system(size: 18))
                        .foregroundStyle(.secondary)
                    Text("No prompts in this project yet. Add image, video, negative or voiceover prompts with version history.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button("Add Prompt…") { isCreatingPrompt = true }
                }
                .padding(Spacing.m)
                .cardSurface()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(sorted.prefix(6).enumerated()), id: \.element.id) { index, prompt in
                        Button {
                            navigation.openPrompt(prompt)
                        } label: {
                            HStack(spacing: Spacing.m) {
                                Image(systemName: prompt.type.symbolName)
                                    .foregroundStyle(prompt.type.tint)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(prompt.title)
                                        .font(.callout.weight(.medium))
                                    if !prompt.text.isEmpty {
                                        Text(prompt.text)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 0)
                                if let scene = prompt.scene {
                                    Text("Scene \(scene.sceneNumber)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Text("\(prompt.text.count) chars")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.tertiary)
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, Spacing.m)
                            .padding(.vertical, Spacing.s)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < min(sorted.count, 6) - 1 {
                            Divider()
                        }
                    }
                }
                .cardSurface()
            }
        }
    }

    private var projectAssetsSection: some View {
        let sorted = project.assets.sorted { $0.createdAt > $1.createdAt }
        return VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(
                title: "Assets",
                subtitle: sorted.isEmpty ? nil : "\(sorted.count)"
            ) {
                Button {
                    isImportingAssets = true
                } label: {
                    Label("Import Files…", systemImage: "plus")
                }
            }

            if sorted.isEmpty {
                HStack(spacing: Spacing.m) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 18))
                        .foregroundStyle(.secondary)
                    Text("No linked media files yet. Import images, videos or audio while keeping originals untouched on disk.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button("Import Files…") { isImportingAssets = true }
                }
                .padding(Spacing.m)
                .cardSurface()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 280), spacing: Spacing.m)], alignment: .leading, spacing: Spacing.m) {
                    ForEach(sorted) { asset in
                        AssetCard(
                            asset: asset,
                            showProjectName: false,
                            onOpen: { pushedAssetID = asset.id },
                            onRelink: { relinkProjectAsset(asset) },
                            onDelete: { assetToDelete = asset }
                        )
                    }
                }
            }
        }
    }

    private func relinkProjectAsset(_ asset: Asset) {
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

    private var statusMenu: some View {
        Menu {
            ForEach(ProjectStatus.allCases) { item in
                Button {
                    changeStatus(item)
                } label: {
                    if project.status == item {
                        Label(item.title, systemImage: "checkmark")
                    } else {
                        Label(item.title, systemImage: item.symbolName)
                    }
                }
            }
        } label: {
            Label(project.status.title, systemImage: project.status.symbolName)
        }
        .help("Change project status")
    }

    private var coverChangeTitle: String {
        switch coverState {
        case .none: return "Add Cover Image…"
        case .loaded: return "Change Cover…"
        case .missing: return "Relink Cover…"
        }
    }

    @MainActor
    private func refreshCoverState() async {
        coverState = CoverImageCache.shared.loadCover(
            for: project.id,
            bookmarkData: project.coverBookmarkData,
            maxPixelSize: 960
        )
    }

    private func changeStatus(_ status: ProjectStatus) {
        do {
            try ProjectService(context: modelContext).updateStatus(project, to: status)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func chooseCover() {
        guard let url = SecurityBookmarkService.pickCoverImage() else { return }
        do {
            let bookmark = try SecurityBookmarkService.createReadOnlyBookmark(for: url)
            try ProjectService(context: modelContext).setCoverBookmark(project, data: bookmark)
            CoverImageCache.shared.invalidate(for: project.id)
            coverState = CoverImageCache.shared.loadCover(
                for: project.id,
                bookmarkData: bookmark,
                maxPixelSize: 960
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func removeCover() {
        do {
            try ProjectService(context: modelContext).setCoverBookmark(project, data: nil)
            CoverImageCache.shared.invalidate(for: project.id)
            coverState = .none
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct CoverTaskKey: Hashable {
    let id: UUID
    let bookmark: Data?
}

/// Right-hand inspector showing metadata, cover reference details and project actions.
private struct ProjectInspectorView: View {
    let project: Project
    let coverState: CoverImageCache.LoadState
    let onChangeStatus: (ProjectStatus) -> Void
    let onChooseCover: () -> Void
    let onRemoveCover: () -> Void
    let onEdit: () -> Void
    let onExport: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Form {
            Section("Details") {
                Picker(
                    "Status",
                    selection: Binding(
                        get: { project.status },
                        set: { onChangeStatus($0) }
                    )
                ) {
                    ForEach(ProjectStatus.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                LabeledContent("Created") {
                    Text(project.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Modified") {
                    Text(project.modifiedAt.formatted(date: .abbreviated, time: .shortened))
                        .foregroundStyle(.secondary)
                }
            }

            Section("Cover Reference") {
                switch coverState {
                case .none:
                    LabeledContent("Status", value: "None")
                    Button("Choose Cover Image…", action: onChooseCover)
                case .loaded(_, let fileName, _):
                    LabeledContent("Status", value: "Linked")
                    if let fileName {
                        LabeledContent("File") {
                            Text(fileName)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("Change Cover…", action: onChooseCover)
                    Button("Remove Cover", role: .destructive, action: onRemoveCover)
                case .missing(let fileName, let path):
                    LabeledContent("Status") {
                        Text("Missing")
                            .foregroundStyle(.orange)
                    }
                    if let fileName {
                        LabeledContent("Last File") {
                            Text(fileName)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let path {
                        LabeledContent("Last Path") {
                            Text(path)
                                .font(.caption.monospaced())
                                .lineLimit(2)
                                .truncationMode(.middle)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                    Button("Relink Cover…", action: onChooseCover)
                    Button("Remove Cover", role: .destructive, action: onRemoveCover)
                }
            }

            Section("Actions") {
                Button("Edit Name & Description…", action: onEdit)
                Button("Export Project…", action: onExport)
                Button("Delete Project…", role: .destructive, action: onDelete)
            }
        }
        .formStyle(.grouped)
    }
}
