import Foundation
import SwiftData

/// A reusable location. Named `StoryLocation` for consistency with the other
/// story entities and to avoid confusion with CoreLocation types.
@Model
final class StoryLocation {
    var id: UUID = UUID()
    var name: String = ""
    var summary: String = ""
    var environment: String = ""
    var lighting: String = ""
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    var project: Project?

    /// Deleting a location clears it from scenes; scenes are kept.
    @Relationship(deleteRule: .nullify, inverse: \StoryScene.location)
    var scenes: [StoryScene] = []

    @Relationship(deleteRule: .nullify, inverse: \Asset.referencedByLocations)
    var referenceAssets: [Asset] = []

    init(name: String, summary: String = "", environment: String = "", lighting: String = "") {
        self.id = UUID()
        self.name = name
        self.summary = summary
        self.environment = environment
        self.lighting = lighting
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}
