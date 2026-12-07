import SwiftUI
import SwiftData

/// Sheet for creating or editing a project, including its referenced cover image.
struct ProjectEditorSheet: View {
    enum Mode {
        case create
        case edit(Project)
    }

    let mode: Mode

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var summary: String
    @State private var status: ProjectStatus
    @State private var coverBookmarkData: Data?
    @State private var coverState: CoverImageCache.LoadState = .none
    @State private var errorMessage: String?
    @FocusState private var isNameFocused: Bool

    private let previewProjectID: UUID

    init(mode: Mode) {
        self.mode = mode
        switch mode {
        case .create:
            self.previewProjectID = UUID()
            _name = State(initialValue: "")
            _summary = State(initialValue: "")
            _status = State(initialValue: .planning)
            _coverBookmarkData = State(initialValue: nil)
        case .edit(let project):
            self.previewProjectID = project.id
            _name = State(initialValue: project.name)
            _summary = State(initialValue: project.summary)
            _status = State(initialValue: project.status)
            _coverBookmarkData = State(initialValue: project.coverBookmarkData)
        }
    }

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var draftMonogram: String {
        let words = name
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == "—" })
            .prefix(2)
        let letters = words.compactMap { $0.first }.map { String($0).uppercased() }
        return letters.isEmpty ? "?" : letters.joined()
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            form
            Divider()
            footer
        }
        .frame(width: 520)
        .onAppear { isNameFocused = true }
        .task(id: coverBookmarkData) {
            coverState = CoverImageCache.shared.loadCover(
                for: previewProjectID,
                bookmarkData: coverBookmarkData,
                maxPixelSize: 480
            )
        }
        .alert(
            isEditing ? "Couldn't Save Changes" : "Couldn't Create Project",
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
            Image(systemName: isEditing ? "slider.horizontal.3" : "folder.badge.plus")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(isEditing ? "Edit Project" : "New Project")
                    .font(.headline)
                Text(isEditing
                     ? "Update project details, status or cover image reference."
                     : "Set up a production workspace. You can change these details later.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
    }

    private var form: some View {
        Form {
            TextField("Name", text: $name, prompt: Text("e.g. Neon Harbor — Episode 1"))
                .focused($isNameFocused)
            TextField("Description", text: $summary, prompt: Text("Logline, visual style or goals"), axis: .vertical)
                .lineLimit(3...6)
            Picker("Status", selection: $status) {
                ForEach(ProjectStatus.allCases) { item in
                    Label(item.title, systemImage: item.symbolName).tag(item)
                }
            }
            coverSection
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .frame(minHeight: 310)
    }

    private var coverSection: some View {
        Section {
            HStack(spacing: Spacing.m) {
                ProjectCoverContent(
                    projectID: previewProjectID,
                    monogram: draftMonogram,
                    loadState: coverState,
                    showMissingBadge: false
                )
                .frame(width: 112, height: 63)
                .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .strokeBorder(Palette.separator, lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    coverStatusLabel
                    HStack(spacing: Spacing.s) {
                        Button(coverActionTitle, action: chooseCover)
                        if coverBookmarkData != nil {
                            Button("Remove", role: .destructive) {
                                coverBookmarkData = nil
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        } header: {
            Text("Cover Image")
        } footer: {
            Text("Referenced in place — the original image file is never moved or copied.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var coverStatusLabel: some View {
        switch coverState {
        case .none:
            Text("No cover image selected")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .loaded(_, let fileName, _):
            Text(fileName ?? "Cover image linked")
                .font(.callout.weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
        case .missing(let fileName, _):
            Label(fileName.map { "Missing: \($0)" } ?? "Cover file missing", systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.orange)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private var coverActionTitle: String {
        switch coverState {
        case .none: return "Choose Image…"
        case .loaded: return "Change…"
        case .missing: return "Relink…"
        }
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(isEditing ? "Save Changes" : "Create Project", action: save)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
        }
        .padding(Spacing.l)
    }

    private func chooseCover() {
        guard let url = SecurityBookmarkService.pickCoverImage() else { return }
        do {
            coverBookmarkData = try SecurityBookmarkService.createReadOnlyBookmark(for: url)
            CoverImageCache.shared.invalidate(for: previewProjectID)
        } catch {
            errorMessage = "Could not create a bookmark for the selected image. \(error.localizedDescription)"
        }
    }

    private func save() {
        let service = ProjectService(context: modelContext)
        do {
            switch mode {
            case .create:
                try service.createProject(
                    name: name,
                    summary: summary,
                    status: status,
                    coverBookmarkData: coverBookmarkData
                )
            case .edit(let project):
                try service.updateProject(
                    project,
                    name: name,
                    summary: summary,
                    status: status,
                    coverBookmarkData: coverBookmarkData
                )
                CoverImageCache.shared.invalidate(for: project.id)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
