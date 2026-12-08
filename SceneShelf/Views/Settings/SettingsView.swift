import SwiftUI
import AppKit

/// Settings, shown both in the sidebar and in the standard Settings window (⌘,).
struct SettingsView: View {
    @AppStorage(AppearancePreference.storageKey) private var appearanceRaw = AppearancePreference.system.rawValue
    @State private var cacheSizeBytes: Int64 = 0
    @State private var clearedConfirmation = false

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

            Section {
                LabeledContent("Cached Thumbnails") {
                    Text(cacheSizeBytes > 0 ? DisplayText.formattedFileSize(cacheSizeBytes) : "Empty")
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Cache") {
                    HStack(spacing: Spacing.s) {
                        Button("Clear Thumbnail Cache") {
                            ThumbnailService.shared.clearCache()
                            CoverImageCache.shared.invalidate(for: UUID())
                            cacheSizeBytes = ThumbnailService.shared.diskCacheSizeBytes()
                            clearedConfirmation = true
                            Task {
                                try? await Task.sleep(for: .seconds(1.5))
                                clearedConfirmation = false
                            }
                        }
                        .disabled(cacheSizeBytes == 0)

                        if clearedConfirmation {
                            Label("Cleared", systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                    }
                }
            } header: {
                Text("Thumbnail Cache")
            } footer: {
                Text("Clearing the thumbnail cache frees temporary preview images only. Original media files on disk are never touched.")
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
        .onAppear {
            cacheSizeBytes = ThumbnailService.shared.diskCacheSizeBytes()
        }
    }
}
