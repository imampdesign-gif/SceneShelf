import Foundation
import SwiftData

/// Version 1 of the SceneShelf schema. Future model changes add a new
/// `VersionedSchema` and a migration stage so existing libraries upgrade safely.
enum SceneShelfSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            Project.self,
            StoryCharacter.self,
            StoryLocation.self,
            StoryScene.self,
            Prompt.self,
            PromptVersion.self,
            Asset.self
        ]
    }
}

enum SceneShelfMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SceneShelfSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
