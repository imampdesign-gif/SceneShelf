import SwiftUI
import SwiftData

/// Searchable library of reusable locations across all projects.
struct LocationsLibraryView: View {
    @Environment(AppNavigation.self) private var navigation
    @Query private var locations: [StoryLocation]
    @Query(sort: \Project.name) private var projects: [Project]

    @State private var searchText = ""
    @State private var projectFilterID: UUID?
    @State private var sortOrder: LibrarySortOrder = .name
    @State private var isCreatingLocation = false
    @State private var editingLocation: StoryLocation?
    @State private var locationToDelete: StoryLocation?

    private let columns = [GridItem(.adaptive(minimum: 220, maximum: 320), spacing: Spacing.l)]

    var body: some View {
        @Bindable var navigation = navigation
        let filter = LocationListFilter(searchText: searchText, projectID: projectFilterID, sortOrder: sortOrder)
        let visibleLocations = filter.apply(to: locations)

        NavigationStack {
            Group {
                if projects.isEmpty {
                    ContentUnavailableView {
                        Label("Create a Project First", systemImage: "folder.badge.plus")
                    } description: {
                        Text("Locations belong to a project and can be reused across multiple scenes.")
                    } actions: {
                        Button("New Project") { navigation.isPresentingNewProject = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else if locations.isEmpty {
                    ContentUnavailableView {
                        Label("No Locations Yet", systemImage: "map")
                    } description: {
                        Text("Add settings with environment details, lighting notes and reference images to reuse across scenes.")
                    } actions: {
                        Button("New Location") { isCreatingLocation = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else if visibleLocations.isEmpty {
                    ContentUnavailableView {
                        Label("No Matching Locations", systemImage: "magnifyingglass")
                    } description: {
                        Text("Try a different search term or project filter.")
                    } actions: {
                        Button("Clear Filters") {
                            searchText = ""
                            projectFilterID = nil
                        }
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.l) {
                            ForEach(visibleLocations) { location in
                                LocationCard(
                                    location: location,
                                    onOpen: { navigation.selectedLocationID = location.id },
                                    onEdit: { editingLocation = location },
                                    onDelete: { locationToDelete = location }
                                )
                            }
                        }
                        .padding(Spacing.xl)
                    }
                }
            }
            .navigationTitle("Locations")
            .navigationSubtitle(subtitle(visible: visibleLocations.count))
            .searchable(text: $searchText, placement: .toolbar, prompt: "Search locations")
            .toolbar {
                ToolbarItem {
                    filterMenu
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isCreatingLocation = true
                    } label: {
                        Label("New Location", systemImage: "plus")
                    }
                    .disabled(projects.isEmpty)
                    .help("Create a new location")
                }
            }
            .navigationDestination(item: $navigation.selectedLocationID) { locationID in
                LocationDetailLoaderView(locationID: locationID)
            }
            .sheet(isPresented: $isCreatingLocation) {
                LocationEditorSheet(mode: .create(preselectedProject: selectedFilterProject))
            }
            .sheet(item: $editingLocation) { location in
                LocationEditorSheet(mode: .edit(location))
            }
            .deleteLocationConfirmation(location: $locationToDelete)
        }
    }

    private var selectedFilterProject: Project? {
        guard let projectFilterID else { return nil }
        return projects.first { $0.id == projectFilterID }
    }

    private var filterMenu: some View {
        Menu {
            Picker("Sort By", selection: $sortOrder) {
                ForEach(LibrarySortOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }
            .pickerStyle(.inline)

            Picker("Project", selection: $projectFilterID) {
                Text("All Projects").tag(UUID?.none)
                ForEach(projects) { project in
                    Text(project.name).tag(UUID?.some(project.id))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Filter & Sort", systemImage: projectFilterID == nil
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
        .help("Filter by project and sort")
    }

    private func subtitle(visible: Int) -> String {
        if visible == locations.count {
            return "\(locations.count) \(locations.count == 1 ? "location" : "locations")"
        }
        return "\(visible) of \(locations.count) locations"
    }
}
