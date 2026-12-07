import SwiftUI

/// First-run dashboard shown when the library has no projects.
struct DashboardEmptyState: View {
    let onNewProject: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.xl) {
                VStack(spacing: Spacing.l) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.accentColor.opacity(0.12))
                            .frame(width: 72, height: 72)
                        Image(systemName: "film.stack")
                            .font(.system(size: 30, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                    }
                    .accessibilityHidden(true)

                    VStack(spacing: Spacing.s) {
                        Text("Start your first production")
                            .font(.system(size: 24, weight: .semibold))
                        Text("Every character, every scene, every asset — in one place. Create a project to organize your next AI video from first idea to final shot.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 460)
                    }

                    Button(action: onNewProject) {
                        Label("New Project", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .help("Create a new project (⌘N)")
                }

                HStack(alignment: .top, spacing: Spacing.m) {
                    FeatureHint(
                        symbolName: "person.crop.rectangle.stack",
                        title: "Consistent characters",
                        message: "Describe each character once and reuse it across every scene."
                    )
                    FeatureHint(
                        symbolName: "rectangle.split.3x1",
                        title: "Ordered scenes",
                        message: "Plan shots as a storyboard with prompts beside each scene."
                    )
                    FeatureHint(
                        symbolName: "lock.doc",
                        title: "Files stay put",
                        message: "Media is referenced in place — originals are never moved or copied."
                    )
                }
                .frame(maxWidth: 720)
            }
            .padding(Spacing.xxl)
            .frame(maxWidth: .infinity)
            .padding(.top, 48)
        }
    }
}

private struct FeatureHint: View {
    let symbolName: String
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Image(systemName: symbolName)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(height: 20)
            Text(title)
                .font(.callout.weight(.semibold))
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.m)
        .cardSurface()
        .accessibilityElement(children: .combine)
    }
}
