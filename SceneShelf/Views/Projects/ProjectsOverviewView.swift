import SwiftUI
import SwiftData

/// Searchable, sortable grid of every project in the library, with navigation into
/// each project's detail workspace.
struct ProjectsOverviewView: View {
    @Environment(AppNavigation.self) private var navigation
    @Query private var projects: [Project]

    @State private var searchText = ""
    @State private var sortOrder: ProjectSortOrder = .lastModified
    @State private var statusFilter: ProjectStatus?

    var body: some View {
        @Bindable var navigation = navigation
        let filter = ProjectListFilter(searchText: searchText, status: statusFilter, sortOrder: sortOrder)
        let visibleProjects = filter.apply(to: projects)

        NavigationStack {
            Group {
                if projects.isEmpty {
                    ContentUnavailableView {
                        Label("No Projects Yet", systemImage: "folder")
                    } description: {
                        Text("Create a project to start organizing characters, locations, scenes and prompts.")
                    } actions: {
                        Button("New Project") { navigation.isPresentingNewProject = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else if visibleProjects.isEmpty {
                    ContentUnavailableView {
                        Label("No Matching Projects", systemImage: "magnifyingglass")
                    } description: {
                        Text("Try a different search term or status filter.")
                    } actions: {
                        Button("Clear Filters") {
                            searchText = ""
                            statusFilter = nil
                        }
                    }
                } else {
                    ScrollView {
                        ProjectCardGrid(projects: visibleProjects) { project in
                            navigation.selectedProjectID = project.id
                        }
                        .padding(Spacing.xl)
                    }
                }
            }
            .navigationTitle("Projects")
            .navigationSubtitle(subtitle(visible: visibleProjects.count))
            .searchable(text: $searchText, placement: .toolbar, prompt: "Search projects")
            .toolbar {
                ToolbarItem {
                    sortAndFilterMenu
                }
                ToolbarItem {
                    Button {
                        navigation.isImportProjectRequested = true
                    } label: {
                        Label("Import JSON…", systemImage: "square.and.arrow.down")
                    }
                    .help("Import an exported SceneShelf project JSON (⇧⌘I)")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        navigation.isPresentingNewProject = true
                    } label: {
                        Label("New Project", systemImage: "plus")
                    }
                    .help("Create a new project (⌘N)")
                }
            }
            .navigationDestination(item: $navigation.selectedProjectID) { projectID in
                ProjectDetailLoaderView(projectID: projectID)
            }
        }
    }

    private var sortAndFilterMenu: some View {
        Menu {
            Picker("Sort By", selection: $sortOrder) {
                ForEach(ProjectSortOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }
            .pickerStyle(.inline)

            Picker("Status", selection: $statusFilter) {
                Text("All Statuses").tag(ProjectStatus?.none)
                ForEach(ProjectStatus.allCases) { status in
                    Text(status.title).tag(ProjectStatus?.some(status))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Sort & Filter", systemImage: statusFilter == nil
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
        .help("Sort and filter projects")
    }

    private func subtitle(visible: Int) -> String {
        if visible == projects.count {
            return "\(projects.count) \(projects.count == 1 ? "project" : "projects")"
        }
        return "\(visible) of \(projects.count) projects"
    }
}
