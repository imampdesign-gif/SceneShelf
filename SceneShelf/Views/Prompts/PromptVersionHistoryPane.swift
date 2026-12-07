import SwiftUI

/// Collapsible inspector showing all saved versions of the selected prompt,
/// with Copy and Restore actions.
struct PromptVersionHistoryPane: View {
    let prompt: Prompt?
    let onRestore: (PromptVersion) -> Void

    @State private var copiedVersionID: UUID?

    var body: some View {
        Group {
            if let prompt {
                let versions = PromptService.orderedVersions(of: prompt)
                if versions.isEmpty {
                    ContentUnavailableView {
                        Label("No Saved Versions", systemImage: "clock.arrow.circlepath")
                    } description: {
                        Text("Save changes to record version snapshots you can compare or restore later.")
                    }
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: Spacing.m) {
                            ForEach(versions) { version in
                                versionCard(version: version, isCurrent: version.text == prompt.text && version.id == versions.first?.id)
                            }
                        }
                        .padding(Spacing.m)
                    }
                }
            } else {
                ContentUnavailableView {
                    Label("Version History", systemImage: "clock.arrow.circlepath")
                } description: {
                    Text("Select a prompt to inspect or restore earlier versions.")
                }
            }
        }
    }

    private func versionCard(version: PromptVersion, isCurrent: Bool) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.xs) {
                Text("v\(version.versionNumber)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(isCurrent ? Color.accentColor.opacity(0.16) : Palette.separator.opacity(0.35), in: Capsule())
                    .foregroundStyle(isCurrent ? Color.accentColor : .primary)

                if isCurrent {
                    Text("Current")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }

                Spacer()

                Text("\(version.text.count) chars")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }

            Text(version.createdAt.formatted(date: .abbreviated, time: .shortened))
                .font(.caption2)
                .foregroundStyle(.secondary)

            if version.text.isEmpty {
                Text("(Empty text)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                Text(version.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(6)
                    .textSelection(.enabled)
            }

            HStack(spacing: Spacing.s) {
                Button {
                    ClipboardHelper.copy(version.text)
                    copiedVersionID = version.id
                    Task {
                        try? await Task.sleep(for: .seconds(1.4))
                        if copiedVersionID == version.id {
                            copiedVersionID = nil
                        }
                    }
                } label: {
                    Label(copiedVersionID == version.id ? "Copied" : "Copy", systemImage: copiedVersionID == version.id ? "checkmark" : "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.borderless)

                Spacer()

                if !isCurrent {
                    Button("Restore") {
                        onRestore(version)
                    }
                    .font(.caption.weight(.medium))
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(Spacing.m)
        .cardSurface(cornerRadius: Radius.medium)
    }
}
