import SwiftUI
import SwiftData

/// Main window: persistent sidebar plus a routed detail workspace.
struct RootView: View {
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppearancePreference.storageKey) private var appearanceRaw = AppearancePreference.system.rawValue

    @State private var importMessage: String?

    var body: some View {
        @Bindable var navigation = navigation

        NavigationSplitView {
            SidebarView(selection: $navigation.selection)
                .navigationSplitViewColumnWidth(min: 200, ideal: 224, max: 300)
        } detail: {
            DetailRouter(item: navigation.selection ?? .dashboard)
        }
        .frame(minWidth: 900, minHeight: 580)
        .sheet(isPresented: $navigation.isPresentingNewProject) {
            ProjectEditorSheet(mode: .create)
        }
        .onChange(of: appearanceRaw, initial: true) { _, newValue in
            (AppearancePreference(rawValue: newValue) ?? .system).apply()
        }
        .onChange(of: navigation.isImportProjectRequested) { _, requested in
            guard requested else { return }
            navigation.isImportProjectRequested = false
            performProjectImport()
        }
        .alert(
            "Project Import",
            isPresented: Binding(
                get: { importMessage != nil },
                set: { if !$0 { importMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importMessage ?? "")
        }
    }

    @MainActor
    private func performProjectImport() {
        guard let url = ImportService.pickJSONFile() else { return }
        do {
            let result = try ImportService(context: modelContext).importProject(from: url)
            navigation.openProject(result.project)
            if result.missingAssetCount > 0 {
                importMessage = "Imported “\(result.project.name)”. \(result.missingAssetCount) referenced asset(s) need relinking in the Asset Manager to grant local file access."
            }
        } catch {
            importMessage = "Couldn't import project: \(error.localizedDescription)"
        }
    }
}

/// Maps a sidebar selection to its workspace view.
struct DetailRouter: View {
    let item: SidebarItem

    var body: some View {
        switch item {
        case .dashboard:
            DashboardView()
        case .projects:
            ProjectsOverviewView()
        case .characters:
            CharactersLibraryView()
        case .locations:
            LocationsLibraryView()
        case .scenes:
            ScenesWorkspaceView()
        case .assets:
            AssetsWorkspaceView()
        case .prompts:
            PromptsWorkspaceView()
        case .settings:
            SettingsView()
        }
    }
}
