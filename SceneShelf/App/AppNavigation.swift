import Foundation
import Observation

/// Top-level navigation state for the main window.
@Observable
final class AppNavigation {
    var selection: SidebarItem? = .dashboard
    /// Project currently open inside the Projects workspace.
    var selectedProjectID: UUID?
    /// Character currently open inside the Characters library.
    var selectedCharacterID: UUID?
    /// Location currently open inside the Locations library.
    var selectedLocationID: UUID?
    /// Scene currently open inside the Scenes workspace.
    var selectedSceneID: UUID?
    /// Prompt currently selected inside the Prompt Manager.
    var selectedPromptID: UUID?
    /// Asset currently open inside the Asset Manager.
    var selectedAssetID: UUID?
    var isPresentingNewProject = false
    var isImportProjectRequested = false

    func openProject(_ project: Project) {
        selection = .projects
        selectedProjectID = project.id
    }

    func openCharacter(_ character: StoryCharacter) {
        selection = .characters
        selectedCharacterID = character.id
    }

    func openLocation(_ location: StoryLocation) {
        selection = .locations
        selectedLocationID = location.id
    }

    func openScene(_ scene: StoryScene) {
        selection = .scenes
        selectedSceneID = scene.id
    }

    func openPrompt(_ prompt: Prompt) {
        selection = .prompts
        selectedPromptID = prompt.id
    }

    func openAsset(_ asset: Asset) {
        selection = .assets
        selectedAssetID = asset.id
    }

    /// Clears any open detail selection pointing inside a project before it is deleted.
    func clearSelections(forDeletedProject project: Project) {
        if selectedProjectID == project.id {
            selectedProjectID = nil
        }
        if let id = selectedCharacterID, project.characters.contains(where: { $0.id == id }) {
            selectedCharacterID = nil
        }
        if let id = selectedLocationID, project.locations.contains(where: { $0.id == id }) {
            selectedLocationID = nil
        }
        if let id = selectedSceneID, project.scenes.contains(where: { $0.id == id }) {
            selectedSceneID = nil
        }
        if let id = selectedPromptID, project.prompts.contains(where: { $0.id == id }) {
            selectedPromptID = nil
        }
        if let id = selectedAssetID, project.assets.contains(where: { $0.id == id }) {
            selectedAssetID = nil
        }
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
