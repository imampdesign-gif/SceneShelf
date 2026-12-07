import SwiftUI
import SwiftData
import AppKit

extension PromptType {
    var tint: Color {
        switch self {
        case .image: return .blue
        case .video: return .purple
        case .negative: return .orange
        case .voiceover: return .teal
        }
    }
}

/// Capsule indicator for a prompt's type.
struct PromptTypeBadge: View {
    let type: PromptType

    var body: some View {
        Label(type.title, systemImage: type.symbolName)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(type.tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(type.tint.opacity(0.12), in: Capsule())
    }
}

/// Sidebar/list row for a prompt inside the Prompt Manager.
struct PromptListRow: View {
    let prompt: Prompt

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: prompt.type.symbolName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(prompt.type.tint)
                    .frame(width: 16)
                Text(prompt.title)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(prompt.modifiedAt, format: .relative(presentation: .named))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            if prompt.text.isEmpty {
                Text("Empty prompt")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            } else {
                Text(prompt.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            HStack(spacing: Spacing.s) {
                if let projectName = prompt.project?.name {
                    Text(projectName)
                        .lineLimit(1)
                }
                if let scene = prompt.scene {
                    Text("· Scene \(scene.sceneNumber)")
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if !prompt.versions.isEmpty {
                    Text("v\(prompt.versions.map(\.versionNumber).max() ?? prompt.versions.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}

struct DeletePromptConfirmationModifier: ViewModifier {
    @Binding var promptToDelete: Prompt?
    var onBeforeDelete: ((Prompt) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Delete “\(promptToDelete?.title ?? "Prompt")”?",
                isPresented: Binding(
                    get: { promptToDelete != nil },
                    set: { if !$0 { promptToDelete = nil } }
                ),
                presenting: promptToDelete
            ) { prompt in
                Button("Delete Prompt", role: .destructive) {
                    promptToDelete = nil
                    onBeforeDelete?(prompt)
                    do {
                        try PromptService(context: modelContext).deletePrompt(prompt)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                Button("Cancel", role: .cancel) { promptToDelete = nil }
            } message: { prompt in
                Text("This removes “\(prompt.title)” and its \(prompt.versions.count) saved version(s). Any linked scene or project remains intact.")
            }
            .alert(
                "Couldn't Delete Prompt",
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

extension View {
    func deletePromptConfirmation(
        prompt: Binding<Prompt?>,
        onBeforeDelete: ((Prompt) -> Void)? = nil
    ) -> some View {
        modifier(DeletePromptConfirmationModifier(promptToDelete: prompt, onBeforeDelete: onBeforeDelete))
    }
}

enum ClipboardHelper {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
