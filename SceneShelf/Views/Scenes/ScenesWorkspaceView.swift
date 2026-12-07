import SwiftUI
import SwiftData

/// Main Scene Manager workspace accessible from the sidebar: supports List & Storyboard
/// views, persistent per-project scene ordering, search, status filtering and quick actions.
struct ScenesWorkspaceView: View {
    @Environment(AppNavigation.self) private var navigation
    @Query private var scenes: [StoryScene]
    @Query(sort: \Project.name) private var projects: [Project]

    @AppStorage("sceneViewMode") private var viewModeRaw = SceneViewMode.storyboard.rawValue
    @State private var searchText = ""
    @State private var projectFilterID: UUID?
    @State private var statusFilter: SceneStatus?
    @State private var isCreatingScene = false

    private var viewMode: SceneViewMode {
        get { SceneViewMode(rawValue: viewModeRaw) ?? .storyboard }
    }

    var body: some View {
        @Bindable var navigation = navigation
        let filter = SceneListFilter(searchText: searchText, projectID: projectFilterID, status: statusFilter)
        let visibleScenes = filter.apply(to: scenes)

        NavigationStack {
            Group {
                if projects.isEmpty {
                    ContentUnavailableView {
                        Label("Create a Project First", systemImage: "folder.badge.plus")
                    } description: {
                        Text("Scenes belong to a project and organize your storyboard, cast, locations, prompts and assets.")
                    } actions: {
                        Button("New Project") { navigation.isPresentingNewProject = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else if scenes.isEmpty {
                    ContentUnavailableView {
                        Label("No Scenes Yet", systemImage: "film.stack")
                    } description: {
                        Text("Create your first scene to start building an ordered storyboard with characters, locations and prompts.")
                    } actions: {
                        Button("New Scene") { isCreatingScene = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else if visibleScenes.isEmpty {
                    ContentUnavailableView {
                        Label("No Matching Scenes", systemImage: "magnifyingglass")
                    } description: {
                        Text("Try a different search term, project or status filter.")
                    } actions: {
                        Button("Clear Filters") {
                            searchText = ""
                            projectFilterID = nil
                            statusFilter = nil
                        }
                    }
                } else {
                    ScrollView {
                        scenesContent(visibleScenes: visibleScenes, canReorder: !filter.isFilteringActive)
                            .padding(Spacing.xl)
                    }
                }
            }
            .navigationTitle("Scenes")
            .navigationSubtitle(subtitle(visible: visibleScenes.count))
            .searchable(text: $searchText, placement: .toolbar, prompt: "Search scenes, characters, prompts")
            .toolbar {
                ToolbarItem {
                    Picker("Layout", selection: $viewModeRaw) {
                        ForEach(SceneViewMode.allCases) { mode in
                            Label(mode.title, systemImage: mode.symbolName).tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .help("Switch between Storyboard and List view")
                }
                ToolbarItem {
                    filterMenu
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isCreatingScene = true
                    } label: {
                        Label("New Scene", systemImage: "plus")
                    }
                    .disabled(projects.isEmpty)
                    .help("Create a new scene")
                }
            }
            .navigationDestination(item: $navigation.selectedSceneID) { sceneID in
                SceneDetailLoaderView(sceneID: sceneID)
            }
            .sheet(isPresented: $isCreatingScene) {
                SceneEditorSheet(mode: .create(preselectedProject: selectedFilterProject))
            }
        }
    }

    @ViewBuilder
    private func scenesContent(visibleScenes: [StoryScene], canReorder: Bool) -> some View {
        if projectFilterID != nil {
            ProjectScenesCollectionView(
                scenes: visibleScenes,
                viewMode: viewMode,
                canReorder: canReorder,
                showProjectNameOnCards: false,
                onOpen: { navigation.selectedSceneID = $0.id }
            )
        } else {
            let grouped = groupedByProject(visibleScenes)
            VStack(alignment: .leading, spacing: Spacing.xxl) {
                ForEach(grouped, id: \.projectID) { group in
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        SectionHeader(
                            title: group.projectName,
                            subtitle: "\(group.scenes.count) \(group.scenes.count == 1 ? "scene" : "scenes")"
                        )
                        ProjectScenesCollectionView(
                            scenes: group.scenes,
                            viewMode: viewMode,
                            canReorder: canReorder,
                            showProjectNameOnCards: false,
                            onOpen: { navigation.selectedSceneID = $0.id }
                        )
                    }
                }
            }
        }
    }

    private struct SceneProjectGroup {
        let projectID: UUID
        let projectName: String
        let scenes: [StoryScene]
    }

    private func groupedByProject(_ scenes: [StoryScene]) -> [SceneProjectGroup] {
        var groups: [UUID: (name: String, scenes: [StoryScene])] = [:]
        for scene in scenes {
            let pid = scene.project?.id ?? UUID()
            let pname = scene.project?.name ?? "Unassigned"
            var entry = groups[pid] ?? (name: pname, scenes: [])
            entry.scenes.append(scene)
            groups[pid] = entry
        }
        return groups.map { SceneProjectGroup(projectID: $0.key, projectName: $0.value.name, scenes: $0.value.scenes) }
            .sorted { $0.projectName.localizedStandardCompare($1.projectName) == .orderedAscending }
    }

    private var selectedFilterProject: Project? {
        guard let projectFilterID else { return nil }
        return projects.first { $0.id == projectFilterID }
    }

    private var filterMenu: some View {
        Menu {
            Picker("Project", selection: $projectFilterID) {
                Text("All Projects").tag(UUID?.none)
                ForEach(projects) { project in
                    Text(project.name).tag(UUID?.some(project.id))
                }
            }
            .pickerStyle(.inline)

            Picker("Status", selection: $statusFilter) {
                Text("All Statuses").tag(SceneStatus?.none)
                ForEach(SceneStatus.allCases) { item in
                    Text(item.title).tag(SceneStatus?.some(item))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Filter", systemImage: (projectFilterID == nil && statusFilter == nil)
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
        .help("Filter scenes by project and status")
    }

    private func subtitle(visible: Int) -> String {
        if visible == scenes.count {
            return "\(scenes.count) \(scenes.count == 1 ? "scene" : "scenes")"
        }
        return "\(visible) of \(scenes.count) scenes"
    }
}
