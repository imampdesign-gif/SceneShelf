import Foundation
import SwiftData

/// A production project. The project owns every character, location, scene,
/// prompt and asset reference created inside it; deleting a project removes
/// those records (never the original media files on disk).
@Model
final class Project {
    var id: UUID = UUID()
    var name: String = ""
    var summary: String = ""
    var statusRaw: String = ProjectStatus.planning.rawValue
    /// Security-scoped bookmark to an optional cover image chosen by the user.
    var coverBookmarkData: Data?
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \StoryCharacter.project)
    var characters: [StoryCharacter] = []

    @Relationship(deleteRule: .cascade, inverse: \StoryLocation.project)
    var locations: [StoryLocation] = []

    @Relationship(deleteRule: .cascade, inverse: \StoryScene.project)
    var scenes: [StoryScene] = []

    @Relationship(deleteRule: .cascade, inverse: \Prompt.project)
    var prompts: [Prompt] = []

    @Relationship(deleteRule: .cascade, inverse: \Asset.project)
    var assets: [Asset] = []

    var status: ProjectStatus {
        get { ProjectStatus(rawValue: statusRaw) ?? .planning }
        set { statusRaw = newValue.rawValue }
    }

    init(name: String, summary: String = "", status: ProjectStatus = .planning) {
        self.id = UUID()
        self.name = name
        self.summary = summary
        self.statusRaw = status.rawValue
        self.createdAt = Date()
        self.modifiedAt = Date()
    }

    /// Marks the project as modified now.
    func touch() {
        modifiedAt = Date()
    }
}
