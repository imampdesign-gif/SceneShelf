import SwiftUI
import SwiftData

/// Sheet for creating or editing a `StoryLocation`.
struct LocationEditorSheet: View {
    enum Mode {
        case create(preselectedProject: Project?)
        case edit(StoryLocation)
    }

    let mode: Mode

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Project.modifiedAt, order: .reverse) private var projects: [Project]

    @State private var selectedProjectID: UUID?
    @State private var name: String
    @State private var summary: String
    @State private var environment: String
    @State private var lighting: String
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
            _summary = State(initialValue: "")
            _environment = State(initialValue: "")
            _lighting = State(initialValue: "")
            _existingAssets = State(initialValue: [])
        case .edit(let location):
            _selectedProjectID = State(initialValue: location.project?.id)
            _name = State(initialValue: location.name)
            _summary = State(initialValue: location.summary)
            _environment = State(initialValue: location.environment)
            _lighting = State(initialValue: location.lighting)
            _existingAssets = State(initialValue: location.referenceAssets)
        }
    }

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var resolvedProject: Project? {
        if case .edit(let location) = mode {
            return location.project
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
            isEditing ? "Couldn't Save Location" : "Couldn't Create Location",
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
            Image(systemName: isEditing ? "map.fill" : "map")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(isEditing ? "Edit Location" : "New Location")
                    .font(.headline)
                Text("Locations can be reused across multiple scenes in a project.")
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

            TextField("Name", text: $name, prompt: Text("e.g. Rainy Neon Alley"))
                .focused($isNameFocused)
            TextField(
                "Description",
                text: $summary,
                prompt: Text("Overview of the setting and layout"),
                axis: .vertical
            )
            .lineLimit(3...6)
            TextField(
                "Environment Details",
                text: $environment,
                prompt: Text("Architecture, props, weather, textures"),
                axis: .vertical
            )
            .lineLimit(2...5)
            TextField(
                "Lighting & Atmosphere",
                text: $lighting,
                prompt: Text("Time of day, color palette, mood, reflections"),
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
            Button(isEditing ? "Save Changes" : "Create Location", action: save)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
        }
        .padding(Spacing.l)
    }

    private func save() {
        guard let project = resolvedProject else { return }
        let locationService = LocationService(context: modelContext)
        let assetService = AssetService(context: modelContext)

        do {
            let newAssets = pendingURLs.isEmpty
                ? []
                : try assetService.importImageReferences(urls: pendingURLs, into: project)

            switch mode {
            case .create:
                try locationService.createLocation(
                    in: project,
                    name: name,
                    summary: summary,
                    environment: environment,
                    lighting: lighting,
                    referenceAssets: newAssets
                )
            case .edit(let location):
                try locationService.updateLocation(
                    location,
                    name: name,
                    summary: summary,
                    environment: environment,
                    lighting: lighting
                )
                for asset in existingAssets where removedAssetIDs.contains(asset.id) {
                    try locationService.detachReferenceAsset(asset, from: location)
                }
                if !newAssets.isEmpty {
                    try locationService.attachReferenceAssets(newAssets, to: location)
                }
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
