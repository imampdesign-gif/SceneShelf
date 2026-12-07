import SwiftUI
import SwiftData

/// Searchable library of every character across all projects, with project filtering.
struct CharactersLibraryView: View {
    @Environment(AppNavigation.self) private var navigation
    @Query private var characters: [StoryCharacter]
    @Query(sort: \Project.name) private var projects: [Project]

    @State private var searchText = ""
    @State private var projectFilterID: UUID?
    @State private var sortOrder: LibrarySortOrder = .name
    @State private var isCreatingCharacter = false
    @State private var editingCharacter: StoryCharacter?
    @State private var characterToDelete: StoryCharacter?

    private let columns = [GridItem(.adaptive(minimum: 220, maximum: 320), spacing: Spacing.l)]

    var body: some View {
        @Bindable var navigation = navigation
        let filter = CharacterListFilter(searchText: searchText, projectID: projectFilterID, sortOrder: sortOrder)
        let visibleCharacters = filter.apply(to: characters)

        NavigationStack {
            Group {
                if projects.isEmpty {
                    ContentUnavailableView {
                        Label("Create a Project First", systemImage: "folder.badge.plus")
                    } description: {
                        Text("Characters belong to a project so their descriptions and reference images stay organized together.")
                    } actions: {
                        Button("New Project") { navigation.isPresentingNewProject = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else if characters.isEmpty {
                    ContentUnavailableView {
                        Label("No Characters Yet", systemImage: "person.2")
                    } description: {
                        Text("Define each character once — physical appearance, clothing and reference images — and keep them consistent across scenes.")
                    } actions: {
                        Button("New Character") { isCreatingCharacter = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else if visibleCharacters.isEmpty {
                    ContentUnavailableView {
                        Label("No Matching Characters", systemImage: "magnifyingglass")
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
                            ForEach(visibleCharacters) { character in
                                CharacterCard(
                                    character: character,
                                    onOpen: { navigation.selectedCharacterID = character.id },
                                    onEdit: { editingCharacter = character },
                                    onDelete: { characterToDelete = character }
                                )
                            }
                        }
                        .padding(Spacing.xl)
                    }
                }
            }
            .navigationTitle("Characters")
            .navigationSubtitle(subtitle(visible: visibleCharacters.count))
            .searchable(text: $searchText, placement: .toolbar, prompt: "Search characters")
            .toolbar {
                ToolbarItem {
                    filterMenu
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isCreatingCharacter = true
                    } label: {
                        Label("New Character", systemImage: "plus")
                    }
                    .disabled(projects.isEmpty)
                    .help("Create a new character")
                }
            }
            .navigationDestination(item: $navigation.selectedCharacterID) { characterID in
                CharacterDetailLoaderView(characterID: characterID)
            }
            .sheet(isPresented: $isCreatingCharacter) {
                CharacterEditorSheet(mode: .create(preselectedProject: selectedFilterProject))
            }
            .sheet(item: $editingCharacter) { character in
                CharacterEditorSheet(mode: .edit(character))
            }
            .deleteCharacterConfirmation(character: $characterToDelete)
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
        if visible == characters.count {
            return "\(characters.count) \(characters.count == 1 ? "character" : "characters")"
        }
        return "\(visible) of \(characters.count) characters"
    }
}
