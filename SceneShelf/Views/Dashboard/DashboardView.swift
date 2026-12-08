import SwiftUI
import SwiftData

struct DashboardView: View {
    @Environment(AppNavigation.self) private var navigation
    @Query(sort: \Project.modifiedAt, order: .reverse) private var projects: [Project]

    private let recentLimit = 8

    var body: some View {
        Group {
            if projects.isEmpty {
                DashboardEmptyState(onNewProject: presentNewProject)
            } else {
                content
            }
        }
        .navigationTitle("Dashboard")
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xxl) {
                DashboardHeader(onNewProject: presentNewProject)
                DashboardStatsRow(summary: LibrarySummary(projects: projects))
                RecentProjectsSection(
                    projects: Array(projects.prefix(recentLimit)),
                    totalCount: projects.count,
                    onOpenProject: { navigation.openProject($0) },
                    onShowAll: {
                        navigation.selectedProjectID = nil
                        navigation.selection = .projects
                    }
                )
            }
            .padding(.horizontal, Spacing.xxl)
            .padding(.vertical, Spacing.xl)
            .frame(maxWidth: 1280, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func presentNewProject() {
        navigation.isPresentingNewProject = true
    }
}

struct DashboardHeader: View {
    let onNewProject: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.l) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(Greeting.text(for: Date()))
                    .font(.system(size: 26, weight: .semibold))
                Text("Creative production, organized.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: Spacing.l)
            Button(action: onNewProject) {
                Label("New Project", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .help("Create a new project (⌘N)")
        }
    }
}

struct DashboardStatsRow: View {
    let summary: LibrarySummary
    @Environment(AppNavigation.self) private var navigation

    private let columns = [GridItem(.adaptive(minimum: 170), spacing: Spacing.m)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.m) {
            statButton(title: "Projects", value: summary.projectCount, symbolName: "folder", tint: .accentColor, destination: .projects)
            statButton(title: "Scenes", value: summary.sceneCount, symbolName: "film.stack", tint: .orange, destination: .scenes)
            statButton(title: "Characters", value: summary.characterCount, symbolName: "person.2", tint: .teal, destination: .characters)
            statButton(title: "Assets", value: summary.assetCount, symbolName: "photo.on.rectangle.angled", tint: .pink, destination: .assets)
        }
    }

    private func statButton(title: String, value: Int, symbolName: String, tint: Color, destination: SidebarItem) -> some View {
        Button {
            navigation.selection = destination
        } label: {
            StatTile(title: title, value: value, symbolName: symbolName, tint: tint)
        }
        .buttonStyle(.plain)
        .help("Open \(title)")
    }
}

struct RecentProjectsSection: View {
    let projects: [Project]
    let totalCount: Int
    let onOpenProject: (Project) -> Void
    let onShowAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "Recent Projects", subtitle: subtitle) {
                Button("View All Projects", action: onShowAll)
                    .buttonStyle(.link)
            }
            ProjectCardGrid(projects: projects, onOpen: onOpenProject)
        }
    }

    private var subtitle: String {
        totalCount > projects.count
            ? "Showing \(projects.count) of \(totalCount)"
            : "\(totalCount) \(totalCount == 1 ? "project" : "projects")"
    }
}
