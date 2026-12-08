import Foundation
import SwiftData

enum CharacterValidationError: LocalizedError, Equatable {
    case emptyName

    var errorDescription: String? {
        switch self {
        case .emptyName:
            return "A character needs a name."
        }
    }
}

/// Persistence operations for `StoryCharacter`.
/// Character descriptions live in one place and are never rewritten per scene.
struct CharacterService {
    let context: ModelContext

    @discardableResult
    func createCharacter(
        in project: Project,
        name: String,
        appearance: String = "",
        clothing: String = "",
        notes: String = "",
        referenceAssets: [Asset] = []
    ) throws -> StoryCharacter {
        let trimmedName = try validatedName(name)
        let character = StoryCharacter(
            name: trimmedName,
            appearance: appearance.trimmingCharacters(in: .whitespacesAndNewlines),
            clothing: clothing.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        context.insert(character)
        project.characters.append(character)
        for asset in referenceAssets where !character.referenceAssets.contains(where: { $0.id == asset.id }) {
            character.referenceAssets.append(asset)
        }
        project.touch()

        do {
            try context.save()
        } catch {
            context.delete(character)
            throw error
        }
        return character
    }

    func updateCharacter(
        _ character: StoryCharacter,
        name: String,
        appearance: String,
        clothing: String,
        notes: String
    ) throws {
        let trimmedName = try validatedName(name)

        let prevName = character.name
        let prevAppearance = character.appearance
        let prevClothing = character.clothing
        let prevNotes = character.notes
        let prevModified = character.modifiedAt

        character.name = trimmedName
        character.appearance = appearance.trimmingCharacters(in: .whitespacesAndNewlines)
        character.clothing = clothing.trimmingCharacters(in: .whitespacesAndNewlines)
        character.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        character.modifiedAt = Date()
        character.project?.touch()

        do {
            try context.save()
        } catch {
            character.name = prevName
            character.appearance = prevAppearance
            character.clothing = prevClothing
            character.notes = prevNotes
            character.modifiedAt = prevModified
            throw error
        }
    }

    func attachReferenceAssets(_ assets: [Asset], to character: StoryCharacter) throws {
        var didChange = false
        let projectID = character.project?.id
        for asset in assets where asset.project?.id == projectID && asset.kind == .image {
            if !character.referenceAssets.contains(where: { $0.id == asset.id }) {
                character.referenceAssets.append(asset)
                didChange = true
            }
        }
        guard didChange else { return }
        character.modifiedAt = Date()
        character.project?.touch()
        try context.save()
    }

    func detachReferenceAsset(_ asset: Asset, from character: StoryCharacter) throws {
        character.referenceAssets.removeAll { $0.id == asset.id }
        character.modifiedAt = Date()
        character.project?.touch()
        try context.save()
    }

    /// Deletes the character record. Linked scenes and reference assets remain intact.
    func deleteCharacter(_ character: StoryCharacter) throws {
        let project = character.project
        context.delete(character)
        project?.touch()
        try context.save()
    }

    private func validatedName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw CharacterValidationError.emptyName
        }
        return trimmed
    }
}
