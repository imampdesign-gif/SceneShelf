import SwiftUI
import SwiftData
import AppKit

extension ProjectStatus {
    var tint: Color {
        switch self {
        case .planning: return .blue
        case .inProgress: return .orange
        case .completed: return .green
        case .archived: return .gray
        }
    }
}

/// Capsule label showing a project's status.
struct StatusBadge: View {
    let status: ProjectStatus

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(status.tint)
                .frame(width: 6, height: 6)
            Text(status.title)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Palette.separator.opacity(0.5), lineWidth: 0.5))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Status: \(status.title)")
    }
}

/// Displays a project's referenced cover image if available, or a monogram fallback.
/// Automatically refreshes stale security-scoped bookmarks when macOS returns updated data.
struct ProjectCoverView: View {
    let project: Project
    var showMissingBadge: Bool = true
    var maxPixelSize: CGFloat = 720

    @Environment(\.modelContext) private var modelContext
    @State private var loadState: CoverImageCache.LoadState = .none

    var body: some View {
        ProjectCoverContent(
            projectID: project.id,
            monogram: project.monogram,
            loadState: loadState,
            showMissingBadge: showMissingBadge
        )
        .task(id: CoverCacheKey(projectID: project.id, bookmarkData: project.coverBookmarkData, maxPixelSize: maxPixelSize)) {
            let state = CoverImageCache.shared.loadCover(
                for: project.id,
                bookmarkData: project.coverBookmarkData,
                maxPixelSize: maxPixelSize
            )
            loadState = state
            if case .loaded(_, _, let refreshed?) = state, project.modelContext != nil {
                try? ProjectService(context: modelContext).refreshCoverBookmark(project, data: refreshed)
            }
        }
    }
}

private struct CoverCacheKey: Hashable {
    let projectID: UUID
    let bookmarkData: Data?
    let maxPixelSize: CGFloat
}

/// Pure cover renderer used both for persisted projects and draft bookmarks inside sheets.
struct ProjectCoverContent: View {
    let projectID: UUID
    let monogram: String
    let loadState: CoverImageCache.LoadState
    var showMissingBadge: Bool = true

    var body: some View {
        let tint = ProjectTint.color(for: projectID)
        ZStack {
            switch loadState {
            case .loaded(let nsImage, _, _):
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
            case .none, .missing:
                Rectangle()
                    .fill(tint.opacity(0.13))
                FilmPerforations(tint: tint)
                Text(monogram)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .foregroundStyle(tint)
            }
        }
        .clipped()
        .overlay(alignment: .bottomTrailing) {
            if showMissingBadge, case .missing = loadState {
                Label("Missing Cover", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Palette.separator.opacity(0.5), lineWidth: 0.5))
                    .padding(Spacing.s)
                    .help("The referenced cover image could not be found at its original location.")
            }
        }
        .accessibilityHidden(true)
    }
}

/// Subtle film-strip perforations along the top and bottom edges.
private struct FilmPerforations: View {
    let tint: Color

    var body: some View {
        VStack {
            row
            Spacer()
            row
        }
        .padding(.vertical, 6)
    }

    private var row: some View {
        HStack(spacing: 6) {
            ForEach(0..<14, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(tint.opacity(0.16))
                    .frame(width: 8, height: 5)
            }
        }
        .frame(maxWidth: .infinity)
        .clipped()
    }
}

/// Project card used on the dashboard and project list.
struct ProjectCard: View {
    let project: Project
    var onOpen: (() -> Void)?
    var onEdit: (() -> Void)?
    var onChangeCover: (() -> Void)?
    var onChangeStatus: ((ProjectStatus) -> Void)?
    var onExport: (() -> Void)?
    var onDelete: (() -> Void)?

    @State private var isHovering = false

    var body: some View {
        Button {
            onOpen?()
        } label: {
            cardBody
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .contextMenu {
            if let onOpen {
                Button("Open Project", systemImage: "arrow.right.circle", action: onOpen)
            }
            if let onEdit {
                Button("Edit Details…", systemImage: "pencil", action: onEdit)
            }
            if let onChangeCover {
                Button("Change Cover Image…", systemImage: "photo", action: onChangeCover)
            }
            if let onChangeStatus {
                Menu("Status", systemImage: "tag") {
                    ForEach(ProjectStatus.allCases) { status in
                        Button {
                            onChangeStatus(status)
                        } label: {
                            if project.status == status {
                                Label(status.title, systemImage: "checkmark")
                            } else {
                                Text(status.title)
                            }
                        }
                    }
                }
            }
            if let onExport {
                Button("Export Project…", systemImage: "square.and.arrow.up", action: onExport)
            }
            if let onDelete {
                Divider()
                Button("Delete Project…", systemImage: "trash", role: .destructive, action: onDelete)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var cardBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProjectCoverView(project: project)
                .frame(maxWidth: .infinity)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    StatusBadge(status: project.status)
                        .padding(Spacing.s)
                }
                .overlay(alignment: .bottom) {
                    Divider()
                }

            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(project.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(project.summary.isEmpty ? "No description" : project.summary)
                    .font(.callout)
                    .foregroundStyle(project.summary.isEmpty ? HierarchicalShapeStyle.tertiary : HierarchicalShapeStyle.secondary)
                    .lineLimit(2, reservesSpace: true)

                HStack(spacing: Spacing.m) {
                    MetricLabel(value: project.scenes.count, symbolName: "film.stack", label: "scenes")
                    MetricLabel(value: project.characters.count, symbolName: "person.2", label: "characters")
                    MetricLabel(value: project.assets.count, symbolName: "photo", label: "assets")
                    Spacer(minLength: Spacing.xs)
                    Text(project.modifiedAt, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .help(project.modifiedAt.formatted(date: .abbreviated, time: .shortened))
                }
                .padding(.top, Spacing.xxs)
            }
            .padding(Spacing.m)
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
        .cardSurface(isHighlighted: isHovering)
        .shadow(color: .black.opacity(isHovering ? 0.08 : 0), radius: 10, y: 3)
    }
}

/// Shared confirmation dialog and error alert for deleting a project.
struct DeleteProjectConfirmationModifier: ViewModifier {
    @Binding var projectToDelete: Project?
    var onBeforeDelete: ((Project) -> Void)?

    @Environment(AppNavigation.self) private var navigation
    @Environment(\.modelContext) private var modelContext
    @State private var deleteErrorMessage: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Delete “\(projectToDelete?.name ?? "Project")”?",
                isPresented: Binding(
                    get: { projectToDelete != nil },
                    set: { if !$0 { projectToDelete = nil } }
                ),
                presenting: projectToDelete
            ) { project in
                Button("Delete Project", role: .destructive) {
                    performDelete(project)
                }
                Button("Cancel", role: .cancel) {
                    projectToDelete = nil
                }
            } message: { project in
                Text("This permanently removes “\(project.name)” and all its characters, locations, scenes, prompts and asset references from SceneShelf. Original media files on disk are never touched.")
            }
            .alert(
                "Couldn't Delete Project",
                isPresented: Binding(
                    get: { deleteErrorMessage != nil },
                    set: { if !$0 { deleteErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(deleteErrorMessage ?? "")
            }
    }

    private func performDelete(_ project: Project) {
        projectToDelete = nil
        navigation.clearSelections(forDeletedProject: project)
        onBeforeDelete?(project)
        do {
            try ProjectService(context: modelContext).deleteProject(project)
        } catch {
            deleteErrorMessage = error.localizedDescription
        }
    }
}

extension View {
    func deleteProjectConfirmation(
        project: Binding<Project?>,
        onBeforeDelete: ((Project) -> Void)? = nil
    ) -> some View {
        modifier(DeleteProjectConfirmationModifier(projectToDelete: project, onBeforeDelete: onBeforeDelete))
    }
}

/// Shared adaptive grid of project cards with built-in open, edit, cover, status and delete actions.
struct ProjectCardGrid: View {
    let projects: [Project]
    let onOpen: (Project) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var editingProject: Project?
    @State private var exportingProject: Project?
    @State private var projectToDelete: Project?
    @State private var actionErrorMessage: String?

    private let columns = [GridItem(.adaptive(minimum: 232, maximum: 340), spacing: Spacing.l)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.l) {
            ForEach(projects) { project in
                ProjectCard(
                    project: project,
                    onOpen: { onOpen(project) },
                    onEdit: { editingProject = project },
                    onChangeCover: { chooseCover(for: project) },
                    onChangeStatus: { updateStatus(of: project, to: $0) },
                    onExport: { exportingProject = project },
                    onDelete: { projectToDelete = project }
                )
            }
        }
        .sheet(item: $editingProject) { project in
            ProjectEditorSheet(mode: .edit(project))
        }
        .sheet(item: $exportingProject) { project in
            ExportProjectSheet(project: project)
        }
        .deleteProjectConfirmation(project: $projectToDelete)
        .alert(
            "Action Failed",
            isPresented: Binding(
                get: { actionErrorMessage != nil },
                set: { if !$0 { actionErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionErrorMessage ?? "")
        }
    }

    private func chooseCover(for project: Project) {
        guard let url = SecurityBookmarkService.pickCoverImage() else { return }
        do {
            let bookmark = try SecurityBookmarkService.createReadOnlyBookmark(for: url)
            try ProjectService(context: modelContext).setCoverBookmark(project, data: bookmark)
            CoverImageCache.shared.invalidate(for: project.id)
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }

    private func updateStatus(of project: Project, to status: ProjectStatus) {
        do {
            try ProjectService(context: modelContext).updateStatus(project, to: status)
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }
}
