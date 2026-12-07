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
                    onShowAll: { navigation.selection = .projects }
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

    private let columns = [GridItem(.adaptive(minimum: 170), spacing: Spacing.m)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.m) {
            StatTile(title: "Projects", value: summary.projectCount, symbolName: "folder", tint: .accentColor)
            StatTile(title: "Scenes", value: summary.sceneCount, symbolName: "film.stack", tint: .orange)
            StatTile(title: "Characters", value: summary.characterCount, symbolName: "person.2", tint: .teal)
            StatTile(title: "Assets", value: summary.assetCount, symbolName: "photo.on.rectangle.angled", tint: .pink)
        }
    }
}

struct RecentProjectsSection: View {
    let projects: [Project]
    let totalCount: Int
    let onShowAll: () -> Void

    private let columns = [GridItem(.adaptive(minimum: 232, maximum: 340), spacing: Spacing.l)]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "Recent Projects", subtitle: subtitle) {
                Button("View All Projects", action: onShowAll)
                    .buttonStyle(.link)
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.l) {
                ForEach(projects) { project in
                    ProjectCard(project: project)
                }
            }
        }
    }

    private var subtitle: String {
        totalCount > projects.count
            ? "Showing \(projects.count) of \(totalCount)"
            : "\(totalCount) \(totalCount == 1 ? "project" : "projects")"
    }
}
