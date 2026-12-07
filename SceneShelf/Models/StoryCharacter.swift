import Foundation
import SwiftData

/// A character that must stay visually consistent across scenes.
/// Named `StoryCharacter` to avoid clashing with `Swift.Character`.
///
/// Scenes link to a character rather than copying its description, so the
/// description is defined exactly once and never rewritten per scene.
@Model
final class StoryCharacter {
    var id: UUID = UUID()
    var name: String = ""
    var appearance: String = ""
    var clothing: String = ""
    var notes: String = ""
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    var project: Project?

    /// Deleting a character only unlinks it from scenes.
    @Relationship(deleteRule: .nullify, inverse: \StoryScene.characters)
    var scenes: [StoryScene] = []

    /// Deleting a character only unlinks its reference assets.
    @Relationship(deleteRule: .nullify, inverse: \Asset.referencedByCharacters)
    var referenceAssets: [Asset] = []

    init(name: String, appearance: String = "", clothing: String = "", notes: String = "") {
        self.id = UUID()
        self.name = name
        self.appearance = appearance
        self.clothing = clothing
        self.notes = notes
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}
