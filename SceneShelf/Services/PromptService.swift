import Foundation
import SwiftData

enum PromptValidationError: LocalizedError, Equatable {
    case emptyTitle

    var errorDescription: String? {
        switch self {
        case .emptyTitle:
            return "A prompt needs a title."
        }
    }
}

/// Persistence and version-history operations for `Prompt` and `PromptVersion`.
/// Prompt text is always stored verbatim and never altered automatically.
struct PromptService {
    let context: ModelContext

    @discardableResult
    func createPrompt(
        in project: Project,
        scene: StoryScene? = nil,
        title: String,
        type: PromptType,
        text: String = ""
    ) throws -> Prompt {
        let trimmedTitle = try validatedTitle(title)

        let prompt = Prompt(title: trimmedTitle, type: type, text: text)
        context.insert(prompt)
        project.prompts.append(prompt)

        if let scene, scene.project?.id == project.id {
            scene.prompts.append(prompt)
        }

        if !text.isEmpty {
            appendVersionSnapshot(to: prompt, text: text)
        }
        project.touch()

        do {
            try context.save()
        } catch {
            context.delete(prompt)
            throw error
        }
        return prompt
    }

    func savePrompt(
        _ prompt: Prompt,
        title: String,
        type: PromptType,
        scene: StoryScene?,
        text: String
    ) throws {
        let trimmedTitle = try validatedTitle(title)
        let textChanged = prompt.text != text
        let metadataChanged = prompt.title != trimmedTitle
            || prompt.type != type
            || prompt.scene?.id != scene?.id

        guard textChanged || metadataChanged else { return }

        prompt.title = trimmedTitle
        prompt.type = type

        if let project = prompt.project {
            prompt.scene = (scene?.project?.id == project.id) ? scene : nil
            project.touch()
        } else {
            prompt.scene = scene
        }

        if textChanged {
            prompt.text = text
            appendVersionSnapshot(to: prompt, text: text)
        } else if prompt.versions.isEmpty && !text.isEmpty {
            appendVersionSnapshot(to: prompt, text: text)
        }

        prompt.modifiedAt = Date()
        try context.save()
    }

    /// Restores an earlier `PromptVersion` verbatim and appends a new version entry
    /// so the previously active text remains preserved in history.
    func restoreVersion(_ version: PromptVersion, on prompt: Prompt) throws {
        guard prompt.text != version.text else { return }
        prompt.text = version.text
        prompt.modifiedAt = Date()
        appendVersionSnapshot(to: prompt, text: version.text)
        prompt.project?.touch()
        try context.save()
    }

    func deletePrompt(_ prompt: Prompt) throws {
        let project = prompt.project
        context.delete(prompt)
        project?.touch()
        try context.save()
    }

    /// Appends a numbered version snapshot without touching the prompt text.
    func appendVersionSnapshot(to prompt: Prompt, text: String) {
        let nextVersion = (prompt.versions.map(\.versionNumber).max() ?? 0) + 1
        let version = PromptVersion(versionNumber: nextVersion, text: text)
        context.insert(version)
        prompt.versions.append(version)
    }

    static func orderedVersions(of prompt: Prompt) -> [PromptVersion] {
        prompt.versions.sorted {
            if $0.versionNumber != $1.versionNumber {
                return $0.versionNumber > $1.versionNumber
            }
            return $0.createdAt > $1.createdAt
        }
    }

    private func validatedTitle(_ title: String) throws -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw PromptValidationError.emptyTitle
        }
        return trimmed
    }
}
