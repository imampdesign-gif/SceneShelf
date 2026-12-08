import SwiftUI
import SwiftData

/// Sheet allowing the user to pick which project receives newly imported file references.
struct AssetImportSheet: View {
    var preselectedProject: Project?
    var onImported: (([Asset]) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Project.modifiedAt, order: .reverse) private var projects: [Project]

    @State private var selectedProjectID: UUID?
    @State private var pendingURLs: [URL] = []
    @State private var errorMessage: String?

    init(preselectedProject: Project? = nil, onImported: (([Asset]) -> Void)? = nil) {
        self.preselectedProject = preselectedProject
        self.onImported = onImported
        _selectedProjectID = State(initialValue: preselectedProject?.id)
    }

    private var resolvedProject: Project? {
        if let selectedProjectID {
            return projects.first { $0.id == selectedProjectID }
        }
        return projects.first
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            form
            Divider()
            footer
        }
        .frame(width: 520, height: 420)
        .onAppear {
            if selectedProjectID == nil, let first = projects.first {
                selectedProjectID = first.id
            }
        }
        .alert(
            "Couldn't Import References",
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
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Import Media References")
                    .font(.headline)
                Text("Original images, videos and audio stay in place and are never moved or copied.")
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

            Section("Selected Files") {
                if pendingURLs.isEmpty {
                    Text("No files selected yet.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(pendingURLs, id: \.self) { url in
                        HStack(spacing: Spacing.s) {
                            Image(systemName: AssetService.detectKind(for: url).symbolName)
                                .foregroundStyle(.secondary)
                            Text(url.lastPathComponent)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("Remove", role: .destructive) {
                                pendingURLs.removeAll { $0 == url }
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                Button {
                    let urls = SecurityBookmarkService.pickMediaURLs(title: "Choose Media Files")
                    for url in urls where !pendingURLs.contains(url) {
                        pendingURLs.append(url)
                    }
                } label: {
                    Label("Choose Files…", systemImage: "folder")
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var footer: some View {
        HStack {
            Text("\(pendingURLs.count) \(pendingURLs.count == 1 ? "file" : "files")")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Import References", action: importFiles)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(pendingURLs.isEmpty || resolvedProject == nil)
        }
        .padding(Spacing.l)
    }

    private func importFiles() {
        guard let project = resolvedProject else { return }
        do {
            let assets = try AssetService(context: modelContext).importMediaReferences(urls: pendingURLs, into: project)
            onImported?(assets)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
