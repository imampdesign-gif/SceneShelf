import SwiftUI

/// Main window: persistent sidebar plus a routed detail workspace.
struct RootView: View {
    @Environment(AppNavigation.self) private var navigation
    @AppStorage(AppearancePreference.storageKey) private var appearanceRaw = AppearancePreference.system.rawValue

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
            PlannedSectionView(
                item: .characters,
                phase: 3,
                message: "Define each character once — appearance, clothing and reference images — and reuse them consistently across every scene."
            )
        case .locations:
            PlannedSectionView(
                item: .locations,
                phase: 3,
                message: "Build a library of reusable locations with environment, lighting and atmosphere notes."
            )
        case .scenes:
            PlannedSectionView(
                item: .scenes,
                phase: 4,
                message: "Plan scenes in order, assign characters and a location, and switch between list and storyboard views."
            )
        case .assets:
            PlannedSectionView(
                item: .assets,
                phase: 6,
                message: "Reference images, videos and audio where they already live. Originals are never moved, renamed or copied."
            )
        case .prompts:
            PlannedSectionView(
                item: .prompts,
                phase: 5,
                message: "Write image, video, negative and voiceover prompts with full version history."
            )
        case .settings:
            SettingsView()
        }
    }
}
