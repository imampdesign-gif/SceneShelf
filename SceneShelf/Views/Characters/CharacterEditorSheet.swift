import SwiftUI
import SwiftData

/// Sheet for creating or editing a `StoryCharacter`.
struct CharacterEditorSheet: View {
    enum Mode {
        case create(preselectedProject: Project?)
        case edit(StoryCharacter)
    }

    let mode: Mode

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Project.modifiedAt, order: .reverse) private var projects: [Project]

    @State private var selectedProjectID: UUID?
    @State private var name: String
    @State private var appearance: String
    @State private var clothing: String
    @State private var notes: String
    @State private var existingAssets: [Asset]
    @State private var removedAssetIDs: Set<UUID> = []
    @State private var pendingURLs: [URL] = []
    @State private var errorMessage: String?
    @FocusState private var isNameFocused: Bool

    init(mode: Mode) {
        self.mode = mode
        switch mode {
        case .create(let preselectedProject):
            _selectedProjectID = State(initialValue: preselectedProject?.id)
            _name = State(initialValue: "")
            _appearance = State(initialValue: "")
            _clothing = State(initialValue: "")
            _notes = State(initialValue: "")
            _existingAssets = State(initialValue: [])
        case .edit(let character):
            _selectedProjectID = State(initialValue: character.project?.id)
            _name = State(initialValue: character.name)
            _appearance = State(initialValue: character.appearance)
            _clothing = State(initialValue: character.clothing)
            _notes = State(initialValue: character.notes)
            _existingAssets = State(initialValue: character.referenceAssets)
        }
    }

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var resolvedProject: Project? {
        if case .edit(let character) = mode {
            return character.project
        }
        if let selectedProjectID {
            return projects.first { $0.id == selectedProjectID }
        }
        return projects.first
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && resolvedProject != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            form
            Divider()
            footer
        }
        .frame(width: 560)
        .onAppear {
            isNameFocused = true
            if selectedProjectID == nil, let first = projects.first {
                selectedProjectID = first.id
            }
        }
        .alert(
            isEditing ? "Couldn't Save Character" : "Couldn't Create Character",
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
            Image(systemName: isEditing ? "person.crop.circle.badge.checkmark" : "person.crop.circle.badge.plus")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(isEditing ? "Edit Character" : "New Character")
                    .font(.headline)
                Text("Character details stay consistent across every linked scene.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
    }

    private var form: some View {
        Form {
            if !isEditing {
                Picker("Project", selection: $selectedProjectID) {
                    ForEach(projects) { project in
                        Text(project.name).tag(UUID?.some(project.id))
                    }
                }
            }

            TextField("Name", text: $name, prompt: Text("e.g. Mira Vance"))
                .focused($isNameFocused)
            TextField(
                "Physical Appearance",
                text: $appearance,
                prompt: Text("Age, build, hair, eyes, scars or distinctive features"),
                axis: .vertical
            )
            .lineLimit(3...6)
            TextField(
                "Clothing",
                text: $clothing,
                prompt: Text("Signature outfit, fabrics, colors, accessories"),
                axis: .vertical
            )
            .lineLimit(2...5)
            TextField(
                "Personality & Notes",
                text: $notes,
                prompt: Text("Demeanor, posture, voice cues or prompt keywords"),
                axis: .vertical
            )
            .lineLimit(2...5)

            PendingReferenceImagesFormSection(
                existingAssets: existingAssets,
                removedAssetIDs: $removedAssetIDs,
                pendingURLs: $pendingURLs
            )
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .frame(minHeight: 420, maxHeight: 540)
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(isEditing ? "Save Changes" : "Create Character", action: save)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
        }
        .padding(Spacing.l)
    }

    private func save() {
        guard let project = resolvedProject else { return }
        let characterService = CharacterService(context: modelContext)
        let assetService = AssetService(context: modelContext)

        do {
            let newAssets = pendingURLs.isEmpty
                ? []
                : try assetService.importImageReferences(urls: pendingURLs, into: project)

            switch mode {
            case .create:
                try characterService.createCharacter(
                    in: project,
                    name: name,
                    appearance: appearance,
                    clothing: clothing,
                    notes: notes,
                    referenceAssets: newAssets
                )
            case .edit(let character):
                try characterService.updateCharacter(
                    character,
                    name: name,
                    appearance: appearance,
                    clothing: clothing,
                    notes: notes
                )
                for asset in existingAssets where removedAssetIDs.contains(asset.id) {
                    try characterService.detachReferenceAsset(asset, from: character)
                }
                if !newAssets.isEmpty {
                    try characterService.attachReferenceAssets(newAssets, to: character)
                }
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
