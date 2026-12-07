import SwiftUI
import SwiftData

/// Modal sheet for creating a new prompt linked to a project and optionally a scene.
struct NewPromptSheet: View {
    var preselectedProject: Project?
    var preselectedScene: StoryScene?
    var preselectedType: PromptType = .image
    var onCreated: ((Prompt) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Project.modifiedAt, order: .reverse) private var projects: [Project]

    @State private var selectedProjectID: UUID?
    @State private var selectedSceneID: UUID?
    @State private var title: String
    @State private var type: PromptType
    @State private var text: String = ""
    @State private var errorMessage: String?
    @FocusState private var isTitleFocused: Bool

    init(
        preselectedProject: Project? = nil,
        preselectedScene: StoryScene? = nil,
        preselectedType: PromptType = .image,
        onCreated: ((Prompt) -> Void)? = nil
    ) {
        self.preselectedProject = preselectedProject
        self.preselectedScene = preselectedScene
        self.preselectedType = preselectedType
        self.onCreated = onCreated
        _selectedProjectID = State(initialValue: preselectedScene?.project?.id ?? preselectedProject?.id)
        _selectedSceneID = State(initialValue: preselectedScene?.id)
        _type = State(initialValue: preselectedType)
        _title = State(initialValue: preselectedScene.map { "\($0.title) — \(preselectedType.title)" } ?? "")
    }

    private var resolvedProject: Project? {
        if let selectedProjectID {
            return projects.first { $0.id == selectedProjectID }
        }
        return projects.first
    }

    private var projectScenes: [StoryScene] {
        guard let project = resolvedProject else { return [] }
        return SceneService.orderedScenes(in: project)
    }

    private var canCreate: Bool {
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
        .frame(width: 560, height: 520)
        .onAppear {
            isTitleFocused = true
            if selectedProjectID == nil, let first = projects.first {
                selectedProjectID = first.id
            }
        }
        .onChange(of: selectedProjectID) { _, newProjectID in
            if let sceneID = selectedSceneID,
               !projectScenes.contains(where: { $0.id == sceneID && $0.project?.id == newProjectID }) {
                selectedSceneID = nil
            }
        }
        .alert(
            "Couldn't Create Prompt",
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
            Image(systemName: "text.quote")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("New Prompt")
                    .font(.headline)
                Text("Link a prompt to a project and optionally to a specific scene.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
    }

    private var form: some View {
        Form {
            Picker("Project", selection: $selectedProjectID) {
                ForEach(projects) { project in
                    Text(project.name).tag(UUID?.some(project.id))
                }
            }

            Picker("Scene (Optional)", selection: $selectedSceneID) {
                Text("Project-wide (No Scene)").tag(UUID?.none)
                ForEach(projectScenes) { scene in
                    Text("Scene \(scene.sceneNumber): \(scene.title)").tag(UUID?.some(scene.id))
                }
            }

            Picker("Type", selection: $type) {
                ForEach(PromptType.allCases) { item in
                    Label(item.title, systemImage: item.symbolName).tag(item)
                }
            }

            TextField("Title", text: $title, prompt: Text("e.g. Harbor Establishing Shot"))
                .focused($isTitleFocused)

            Section("Prompt Text") {
                TextEditor(text: $text)
                    .font(.body)
                    .autocorrectionDisabled()
                    .frame(minHeight: 150)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var footer: some View {
        HStack {
            Text("\(text.count) characters")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Create Prompt", action: create)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canCreate)
        }
        .padding(Spacing.l)
    }

    private func create() {
        guard let project = resolvedProject else { return }
        let scene = projectScenes.first { $0.id == selectedSceneID }
        do {
            let prompt = try PromptService(context: modelContext).createPrompt(
                in: project,
                scene: scene,
                title: title,
                type: type,
                text: text
            )
            onCreated?(prompt)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
