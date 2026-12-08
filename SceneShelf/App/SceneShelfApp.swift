import SwiftUI
import SwiftData

@main
struct SceneShelfApp: App {
    private let containerResult: Result<ModelContainer, Error>
    @State private var navigation = AppNavigation()

    init() {
        containerResult = Result { try AppModelContainer.makeDefault() }
    }

    var body: some Scene {
        Window("SceneShelf", id: "main") {
            switch containerResult {
            case .success(let container):
                RootView()
                    .environment(navigation)
                    .modelContainer(container)
            case .failure(let error):
                StoreErrorView(error: error)
            }
        }
        .defaultSize(width: 1240, height: 800)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Project…") {
                    navigation.isPresentingNewProject = true
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!isLibraryAvailable)

                Button("Import Project (JSON)…") {
                    navigation.isImportProjectRequested = true
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(!isLibraryAvailable)
            }
            SidebarCommands()
            GoCommands(navigation: navigation)
        }

        Settings {
            SettingsView()
                .frame(width: 480, height: 420)
        }
    }

    private var isLibraryAvailable: Bool {
        if case .success = containerResult { return true }
        return false
    }
}

/// "Go" menu with ⌘1…⌘8 shortcuts for each sidebar section.
private struct GoCommands: Commands {
    let navigation: AppNavigation

    var body: some Commands {
        CommandMenu("Go") {
            ForEach(Array(SidebarItem.allCases.enumerated()), id: \.element) { index, item in
                Button(item.title) {
                    navigation.selection = item
                }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
        }
    }
}
