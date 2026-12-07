import Foundation
import SwiftData

/// A prompt belonging to a project and optionally to a scene.
/// SceneShelf never modifies prompt text automatically.
@Model
final class Prompt {
    var id: UUID = UUID()
    var title: String = ""
    var typeRaw: String = PromptType.image.rawValue
    var text: String = ""
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    var project: Project?

    /// Inverse is declared on `StoryScene.prompts`.
    var scene: StoryScene?

    @Relationship(deleteRule: .cascade, inverse: \PromptVersion.prompt)
    var versions: [PromptVersion] = []

    var type: PromptType {
        get { PromptType(rawValue: typeRaw) ?? .image }
        set { typeRaw = newValue.rawValue }
    }

    init(title: String, type: PromptType, text: String = "") {
        self.id = UUID()
        self.title = title
        self.typeRaw = type.rawValue
        self.text = text
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}
