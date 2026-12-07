import Foundation
import Observation

/// Top-level navigation state for the main window.
@Observable
final class AppNavigation {
    var selection: SidebarItem? = .dashboard
    /// Project currently open inside the Projects workspace.
    var selectedProjectID: UUID?
    var isPresentingNewProject = false

    func openProject(_ project: Project) {
        selection = .projects
        selectedProjectID = project.id
    }
}

/// Sections shown in the sidebar.
enum SidebarItem: String, CaseIterable, Identifiable, Hashable {
    case dashboard
    case projects
    case characters
    case locations
    case scenes
    case assets
    case prompts
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .projects: return "Projects"
        case .characters: return "Characters"
        case .locations: return "Locations"
        case .scenes: return "Scenes"
        case .assets: return "Assets"
        case .prompts: return "Prompts"
        case .settings: return "Settings"
        }
    }

    var symbolName: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .projects: return "folder"
        case .characters: return "person.2"
        case .locations: return "map"
        case .scenes: return "film.stack"
        case .assets: return "photo.on.rectangle.angled"
        case .prompts: return "text.quote"
        case .settings: return "gearshape"
        }
    }

    /// Items listed under the "Library" sidebar section.
    static let librarySections: [SidebarItem] = [.projects, .characters, .locations, .scenes, .assets, .prompts]
}
