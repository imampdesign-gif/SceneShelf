import SwiftUI
import SwiftData

/// Dedicated large prompt editor supporting metadata, verbatim text editing,
/// save, clipboard copy, character count, timestamps and version history restore.
struct PromptEditorPane: View {
    let prompt: Prompt
    @Binding var isHistoryPresented: Bool
    let onDelete: () -> Void

    @Environment(AppNavigation.self) private var navigation
    @Environment(\.modelContext) private var modelContext

    @State private var draftTitle = ""
    @State private var draftType: PromptType = .image
    @State private var draftSceneID: UUID?
    @State private var draftText = ""
    @State private var copied = false
    @State private var errorMessage: String?

    private var projectScenes: [StoryScene] {
        guard let project = prompt.project else { return [] }
        return SceneService.orderedScenes(in: project)
    }

    private var hasUnsavedChanges: Bool {
        let trimmedTitle = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedTitle != prompt.title
            || draftType != prompt.type
            || draftSceneID != prompt.scene?.id
            || draftText != prompt.text
    }

    private var canSave: Bool {
        hasUnsavedChanges && !draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            editorHeader
            Divider()
            editorSurface
            Divider()
            editorFooter
        }
        .task(id: EditorSyncKey(id: prompt.id, modifiedAt: prompt.modifiedAt, versionCount: prompt.versions.count)) {
            syncDraftFromModel()
        }
        .alert(
            "Couldn't Save Prompt",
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

    private var editorHeader: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.m) {
                PromptTypeBadge(type: draftType)

                if let project = prompt.project {
                    Button {
                        navigation.openProject(project)
                    } label: {
                        Label(project.name, systemImage: "folder")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if let scene = projectScenes.first(where: { $0.id == draftSceneID }) {
                    Button {
                        navigation.openScene(scene)
                    } label: {
                        Label("Scene \(scene.sceneNumber): \(scene.title)", systemImage: "film.stack")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Spacer(minLength: 0)

                if hasUnsavedChanges {
                    Text("Unsaved changes")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.12), in: Capsule())
                }

                Button("Delete…", systemImage: "trash", role: .destructive, action: onDelete)
                    .buttonStyle(.borderless)
                    .help("Delete this prompt")
            }

            TextField("Prompt Title", text: $draftTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 20, weight: .semibold))

            HStack(spacing: Spacing.l) {
                Picker("Type", selection: $draftType) {
                    ForEach(PromptType.allCases) { item in
                        Label(item.title, systemImage: item.symbolName).tag(item)
                    }
                }
                .frame(maxWidth: 210)

                Picker("Scene", selection: $draftSceneID) {
                    Text("Project-wide (No Scene)").tag(UUID?.none)
                    ForEach(projectScenes) { scene in
                        Text("Scene \(scene.sceneNumber): \(scene.title)").tag(UUID?.some(scene.id))
                    }
                }
                .frame(maxWidth: 280)

                Spacer(minLength: 0)
            }

            HStack(spacing: Spacing.l) {
                Label("Created \(prompt.createdAt.formatted(date: .abbreviated, time: .shortened))", systemImage: "calendar")
                Label("Modified \(prompt.modifiedAt.formatted(date: .abbreviated, time: .shortened))", systemImage: "clock")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(Spacing.l)
    }

    private var editorSurface: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            TextEditor(text: $draftText)
                .font(.system(size: 14))
                .lineSpacing(4)
                .autocorrectionDisabled()
                .scrollContentBackground(.hidden)
                .padding(Spacing.m)
                .cardSurface(cornerRadius: Radius.medium)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var editorFooter: some View {
        HStack(spacing: Spacing.m) {
            HStack(spacing: Spacing.m) {
                Text("\(PromptStats.characterCount(for: draftText)) characters")
                Text("·")
                Text("\(PromptStats.wordCount(for: draftText)) words")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)

            Spacer(minLength: 0)

            if hasUnsavedChanges {
                Button("Discard", action: syncDraftFromModel)
            }

            Button {
                ClipboardHelper.copy(draftText)
                copied = true
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    copied = false
                }
            } label: {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .help("Copy prompt text to clipboard")

            Button {
                isHistoryPresented.toggle()
            } label: {
                Label("History (\(prompt.versions.count))", systemImage: "clock.arrow.circlepath")
            }
            .help("Show version history")

            Button("Save", action: save)
                .keyboardShortcut("s", modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
    }

    private func syncDraftFromModel() {
        draftTitle = prompt.title
        draftType = prompt.type
        draftSceneID = prompt.scene?.id
        draftText = prompt.text
    }

    private func save() {
        let selectedScene = projectScenes.first { $0.id == draftSceneID }
        do {
            try PromptService(context: modelContext).savePrompt(
                prompt,
                title: draftTitle,
                type: draftType,
                scene: selectedScene,
                text: draftText
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct EditorSyncKey: Hashable {
    let id: UUID
    let modifiedAt: Date
    let versionCount: Int
}
