import SwiftUI
import SwiftData
import AppKit

/// Sheet for verifying asset availability and exporting a `Project` as JSON, Markdown or ZIP.
struct ExportProjectSheet: View {
    let project: Project

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var selectedFormat: ExportFormat = .zip
    @State private var missingAssetCount = 0
    @State private var totalAssetCount = 0
    @State private var coverMissing = false
    @State private var hasVerified = false
    @State private var exportedURL: URL?
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
            Divider()
            footer
        }
        .frame(width: 540)
        .task {
            verifyProjectFiles()
        }
        .alert(
            "Export Failed",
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
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Export “\(project.name)”")
                    .font(.headline)
                    .lineLimit(1)
                Text("Export project structure, characters, locations, ordered scenes, prompts and asset metadata.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
    }

    private var content: some View {
        Form {
            Section("Format") {
                Picker("Export Format", selection: $selectedFormat) {
                    ForEach(ExportFormat.allCases) { format in
                        Text(format.title).tag(format)
                    }
                }
                .pickerStyle(.radioGroup)

                Text(selectedFormat.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Project Contents") {
                LabeledContent("Scenes", value: "\(project.scenes.count)")
                LabeledContent("Characters", value: "\(project.characters.count)")
                LabeledContent("Locations", value: "\(project.locations.count)")
                LabeledContent("Prompts", value: "\(project.prompts.count)")
                LabeledContent("Asset References", value: "\(totalAssetCount)")
            }

            Section {
                if hasVerified {
                    if missingAssetCount == 0 && !coverMissing {
                        Label(
                            totalAssetCount == 0
                                ? "No asset references to verify"
                                : "All \(totalAssetCount) referenced media files are available",
                            systemImage: "checkmark.circle.fill"
                        )
                        .foregroundStyle(.green)
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(
                                "\(missingAssetCount) missing asset(s)\(coverMissing ? " + missing cover" : "") detected",
                                systemImage: "exclamationmark.triangle.fill"
                            )
                            .foregroundStyle(.orange)
                            Text("Missing files will be clearly listed in the exported file.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    ProgressView("Checking referenced files…")
                }

                Text(ExportService.mediaStorageNotice)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Media Reference Status")
            }

            if let exportedURL {
                Section("Exported") {
                    HStack {
                        Label(exportedURL.lastPathComponent, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button("Reveal in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([exportedURL])
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .frame(minHeight: 370)
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button(exportedURL == nil ? "Cancel" : "Done", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Export…", action: runExport)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
        }
        .padding(Spacing.l)
    }

    private func verifyProjectFiles() {
        do {
            let payload = try ExportService(context: modelContext).buildPayload(for: project)
            totalAssetCount = payload.missingFilesSummary.totalAssetReferences
            missingAssetCount = payload.missingFilesSummary.missingCount
            coverMissing = payload.missingFilesSummary.coverImageMissing
            hasVerified = true
        } catch {
            hasVerified = true
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func runExport() {
        let panel = NSSavePanel()
        panel.title = "Export \(project.name)"
        panel.prompt = "Export"
        panel.allowedContentTypes = [selectedFormat.contentType]
        let baseName = ExportService.sanitizedFileName(project.name)
        let suffix = selectedFormat == .zip ? "-export" : ""
        panel.nameFieldStringValue = "\(baseName)\(suffix).\(selectedFormat.fileExtension)"
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        do {
            let payload = try ExportService(context: modelContext).exportProject(project, format: selectedFormat, to: destinationURL)
            totalAssetCount = payload.missingFilesSummary.totalAssetReferences
            missingAssetCount = payload.missingFilesSummary.missingCount
            coverMissing = payload.missingFilesSummary.coverImageMissing
            exportedURL = destinationURL
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
