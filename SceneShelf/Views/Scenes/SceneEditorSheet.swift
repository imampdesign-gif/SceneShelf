import SwiftUI
import SwiftData

/// Sheet for creating or editing a `StoryScene` including cast, location, prompts and assets.
struct SceneEditorSheet: View {
    enum Mode {
        case create(preselectedProject: Project?)
        case edit(StoryScene)
    }

    let mode: Mode

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Project.modifiedAt, order: .reverse) private var projects: [Project]

    @State private var selectedProjectID: UUID?
    @State private var title: String
    @State private var summary: String
    @State private var action: String
    @State private var durationText: String
    @State private var status: SceneStatus
    @State private var selectedCharacterIDs: Set<UUID>
    @State private var selectedLocationID: UUID?

    @State private var imagePromptText: String
    @State private var videoPromptText: String
    @State private var negativePromptText: String
    @State private var voiceoverText: String

    @State private var existingReferenceAssets: [Asset]
    @State private var removedReferenceAssetIDs: Set<UUID> = []
    @State private var pendingReferenceURLs: [URL] = []

    @State private var existingGeneratedAssets: [Asset]
    @State private var removedGeneratedAssetIDs: Set<UUID> = []
    @State private var pendingGeneratedURLs: [URL] = []

    @State private var errorMessage: String?
    @FocusState private var isTitleFocused: Bool

    init(mode: Mode) {
        self.mode = mode
        switch mode {
        case .create(let preselectedProject):
            _selectedProjectID = State(initialValue: preselectedProject?.id)
            _title = State(initialValue: "")
            _summary = State(initialValue: "")
            _action = State(initialValue: "")
            _durationText = State(initialValue: "")
            _status = State(initialValue: .draft)
            _selectedCharacterIDs = State(initialValue: [])
            _selectedLocationID = State(initialValue: nil)
            _imagePromptText = State(initialValue: "")
            _videoPromptText = State(initialValue: "")
            _negativePromptText = State(initialValue: "")
            _voiceoverText = State(initialValue: "")
            _existingReferenceAssets = State(initialValue: [])
            _existingGeneratedAssets = State(initialValue: [])
        case .edit(let scene):
            _selectedProjectID = State(initialValue: scene.project?.id)
            _title = State(initialValue: scene.title)
            _summary = State(initialValue: scene.summary)
            _action = State(initialValue: scene.action)
            _durationText = State(initialValue: scene.durationSeconds > 0 ? String(format: "%g", scene.durationSeconds) : "")
            _status = State(initialValue: scene.status)
            _selectedCharacterIDs = State(initialValue: Set(scene.characters.map(\.id)))
            _selectedLocationID = State(initialValue: scene.location?.id)
            _imagePromptText = State(initialValue: SceneService.prompt(of: .image, in: scene)?.text ?? "")
            _videoPromptText = State(initialValue: SceneService.prompt(of: .video, in: scene)?.text ?? "")
            _negativePromptText = State(initialValue: SceneService.prompt(of: .negative, in: scene)?.text ?? "")
            _voiceoverText = State(initialValue: SceneService.prompt(of: .voiceover, in: scene)?.text ?? "")
            _existingReferenceAssets = State(initialValue: scene.referenceAssets)
            _existingGeneratedAssets = State(initialValue: scene.generatedAssets)
        }
    }

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var resolvedProject: Project? {
        if case .edit(let scene) = mode {
            return scene.project
        }
        if let selectedProjectID {
            return projects.first { $0.id == selectedProjectID }
        }
        return projects.first
    }

    private var projectCharacters: [StoryCharacter] {
        (resolvedProject?.characters ?? []).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private var projectLocations: [StoryLocation] {
        (resolvedProject?.locations ?? []).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && resolvedProject != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            form
            Divider()
            footer
        }
        .frame(width: 640, height: 640)
        .onAppear {
            isTitleFocused = true
            if selectedProjectID == nil, let first = projects.first {
                selectedProjectID = first.id
            }
        }
        .onChange(of: selectedProjectID) { _, _ in
            if !isEditing {
                selectedCharacterIDs.removeAll()
                selectedLocationID = nil
            }
        }
        .alert(
            isEditing ? "Couldn't Save Scene" : "Couldn't Create Scene",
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

    private var header: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: isEditing ? "film.stack.fill" : "film.stack")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(isEditing ? "Edit Scene" : "New Scene")
                    .font(.headline)
                Text("Organize scene narrative, cast, setting, prompts and media references.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
    }

    private var form: some View {
        Form {
            Section("Scene Details") {
                if !isEditing {
                    Picker("Project", selection: $selectedProjectID) {
                        ForEach(projects) { project in
                            Text(project.name).tag(UUID?.some(project.id))
                        }
                    }
                }
                TextField("Title", text: $title, prompt: Text("e.g. Arrival at Neon Harbor"))
                    .focused($isTitleFocused)
                Picker("Status", selection: $status) {
                    ForEach(SceneStatus.allCases) { item in
                        Label(item.title, systemImage: item.symbolName).tag(item)
                    }
                }
                TextField("Duration (seconds)", text: $durationText, prompt: Text("e.g. 5"))
                TextField("Description", text: $summary, prompt: Text("What happens visually in this scene"), axis: .vertical)
                    .lineLimit(2...5)
                TextField("Action / Movement", text: $action, prompt: Text("Camera motion, subject blocking, pacing"), axis: .vertical)
                    .lineLimit(2...5)
            }

            Section("Location & Characters") {
                Picker("Location", selection: $selectedLocationID) {
                    Text("No Location").tag(UUID?.none)
                    ForEach(projectLocations) { location in
                        Text(location.name).tag(UUID?.some(location.id))
                    }
                }

                if projectCharacters.isEmpty {
                    Text("No characters in this project yet.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("Assigned Characters")
                            .font(.callout.weight(.medium))
                        ForEach(projectCharacters) { character in
                            Toggle(
                                isOn: Binding(
                                    get: { selectedCharacterIDs.contains(character.id) },
                                    set: { included in
                                        if included {
                                            selectedCharacterIDs.insert(character.id)
                                        } else {
                                            selectedCharacterIDs.remove(character.id)
                                        }
                                    }
                                )
                            ) {
                                HStack {
                                    Text(character.name)
                                    if !character.appearance.isEmpty {
                                        Text("— \(character.appearance)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Section("Prompts") {
                TextField("Image Prompt", text: $imagePromptText, prompt: Text("Key visual still prompt"), axis: .vertical)
                    .lineLimit(2...6)
                TextField("Video Prompt", text: $videoPromptText, prompt: Text("Motion / video generation prompt"), axis: .vertical)
                    .lineLimit(2...6)
                TextField("Negative Prompt", text: $negativePromptText, prompt: Text("Elements to exclude"), axis: .vertical)
                    .lineLimit(2...4)
                TextField("Voiceover / Narration", text: $voiceoverText, prompt: Text("Spoken narration or dialogue"), axis: .vertical)
                    .lineLimit(2...5)
            }

            PendingMediaAssetsSection(
                title: "Reference Assets",
                existingAssets: existingReferenceAssets,
                removedAssetIDs: $removedReferenceAssetIDs,
                pendingURLs: $pendingReferenceURLs
            )

            PendingMediaAssetsSection(
                title: "Generated Assets",
                existingAssets: existingGeneratedAssets,
                removedAssetIDs: $removedGeneratedAssetIDs,
                pendingURLs: $pendingGeneratedURLs
            )
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(isEditing ? "Save Changes" : "Create Scene", action: save)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
        }
        .padding(Spacing.l)
    }

    private func parseDuration() throws -> Double {
        let trimmed = durationText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        guard let seconds = Double(normalized), seconds >= 0, seconds.isFinite else {
            throw SceneValidationError.negativeDuration
        }
        return seconds
    }

    private func save() {
        guard let project = resolvedProject else { return }
        let sceneService = SceneService(context: modelContext)
        let assetService = AssetService(context: modelContext)

        do {
            let duration = try parseDuration()
            let characters = projectCharacters.filter { selectedCharacterIDs.contains($0.id) }
            let location = projectLocations.first { $0.id == selectedLocationID }

            let promptTexts: [PromptType: String] = [
                .image: imagePromptText,
                .video: videoPromptText,
                .negative: negativePromptText,
                .voiceover: voiceoverText
            ]

            let newReferenceAssets = pendingReferenceURLs.isEmpty
                ? []
                : try assetService.importMediaReferences(urls: pendingReferenceURLs, into: project)
            let newGeneratedAssets = pendingGeneratedURLs.isEmpty
                ? []
                : try assetService.importMediaReferences(urls: pendingGeneratedURLs, into: project)

            switch mode {
            case .create:
                try sceneService.createScene(
                    in: project,
                    title: title,
                    summary: summary,
                    action: action,
                    durationSeconds: duration,
                    status: status,
                    characters: characters,
                    location: location,
                    promptTexts: promptTexts,
                    referenceAssets: newReferenceAssets,
                    generatedAssets: newGeneratedAssets
                )
            case .edit(let scene):
                try sceneService.updateScene(
                    scene,
                    title: title,
                    summary: summary,
                    action: action,
                    durationSeconds: duration,
                    status: status,
                    characters: characters,
                    location: location,
                    promptTexts: promptTexts
                )
                for asset in existingReferenceAssets where removedReferenceAssetIDs.contains(asset.id) {
                    try sceneService.detachAsset(asset, from: scene, role: .reference)
                }
                for asset in existingGeneratedAssets where removedGeneratedAssetIDs.contains(asset.id) {
                    try sceneService.detachAsset(asset, from: scene, role: .generated)
                }
                if !newReferenceAssets.isEmpty {
                    try sceneService.attachAssets(newReferenceAssets, to: scene, role: .reference)
                }
                if !newGeneratedAssets.isEmpty {
                    try sceneService.attachAssets(newGeneratedAssets, to: scene, role: .generated)
                }
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct PendingMediaAssetsSection: View {
    let title: String
    let existingAssets: [Asset]
    @Binding var removedAssetIDs: Set<UUID>
    @Binding var pendingURLs: [URL]

    private var keptAssets: [Asset] {
        existingAssets.filter { !removedAssetIDs.contains($0.id) }
    }

    var body: some View {
        Section(title) {
            ForEach(keptAssets) { asset in
                HStack(spacing: Spacing.s) {
                    Image(systemName: asset.isMissing ? "exclamationmark.triangle.fill" : asset.kind.symbolName)
                        .foregroundStyle(asset.isMissing ? .orange : .secondary)
                    Text(asset.fileName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Remove", role: .destructive) {
                        removedAssetIDs.insert(asset.id)
                    }
                    .buttonStyle(.borderless)
                }
            }

            ForEach(pendingURLs, id: \.self) { url in
                HStack(spacing: Spacing.s) {
                    Image(systemName: AssetService.detectKind(for: url).symbolName)
                        .foregroundStyle(Color.accentColor)
                    Text(url.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Remove", role: .destructive) {
                        pendingURLs.removeAll { $0 == url }
                    }
                    .buttonStyle(.borderless)
                }
            }

            Button {
                let urls = SecurityBookmarkService.pickMediaURLs(title: "Add \(title)")
                for url in urls where !pendingURLs.contains(url) {
                    pendingURLs.append(url)
                }
            } label: {
                Label("Add \(title)…", systemImage: "plus")
            }
        }
    }
}
