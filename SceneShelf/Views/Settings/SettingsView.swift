import SwiftUI
import AppKit

/// Settings, shown both in the sidebar and in the standard Settings window (⌘,).
struct SettingsView: View {
    @AppStorage(AppearancePreference.storageKey) private var appearanceRaw = AppearancePreference.system.rawValue

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $appearanceRaw) {
                    ForEach(AppearancePreference.allCases) { preference in
                        Text(preference.title).tag(preference.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                LabeledContent("Location") {
                    Text(AppModelContainer.libraryDirectory.path(percentEncoded: false))
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
                LabeledContent("Library Folder") {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([AppModelContainer.libraryDirectory])
                    }
                }
            } header: {
                Text("Library")
            } footer: {
                Text("Project data is stored locally on this Mac. Media files stay in their original locations — SceneShelf references them and never moves, renames or copies them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("About") {
                LabeledContent("Version", value: AppInfo.versionString)
                LabeledContent("SceneShelf", value: "Creative production, organized.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }
}
