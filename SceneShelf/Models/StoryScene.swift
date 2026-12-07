import Foundation
import SwiftData

/// A scene in a project's storyboard. Named `StoryScene` to avoid clashing
/// with SwiftUI's `Scene` protocol.
///
/// Prompts are stored as `Prompt` records (not plain strings) so the Prompt
/// Manager and the scene editor share one source of truth with version history.
@Model
final class StoryScene {
    var id: UUID = UUID()
    /// Persistent position within the project. The displayed scene number is derived from it.
    var orderIndex: Int = 0
    var title: String = ""
    var summary: String = ""
    var action: String = ""
    var durationSeconds: Double = 0
    var statusRaw: String = SceneStatus.draft.rawValue
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    var project: Project?

    /// Inverse is declared on `StoryCharacter.scenes`.
    var characters: [StoryCharacter] = []

    /// Inverse is declared on `StoryLocation.scenes`.
    var location: StoryLocation?

    /// Deleting a scene keeps its prompts in the project but unlinks them.
    @Relationship(deleteRule: .nullify, inverse: \Prompt.scene)
    var prompts: [Prompt] = []

    @Relationship(deleteRule: .nullify, inverse: \Asset.referencedByScenes)
    var referenceAssets: [Asset] = []

    @Relationship(deleteRule: .nullify, inverse: \Asset.generatedForScenes)
    var generatedAssets: [Asset] = []

    var status: SceneStatus {
        get { SceneStatus(rawValue: statusRaw) ?? .draft }
        set { statusRaw = newValue.rawValue }
    }

    var sceneNumber: Int { orderIndex + 1 }

    init(title: String, orderIndex: Int, summary: String = "", status: SceneStatus = .draft) {
        self.id = UUID()
        self.title = title
        self.orderIndex = orderIndex
        self.summary = summary
        self.statusRaw = status.rawValue
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}
