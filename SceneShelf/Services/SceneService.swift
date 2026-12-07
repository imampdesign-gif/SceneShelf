import Foundation
import SwiftData

enum SceneValidationError: LocalizedError, Equatable {
    case emptyTitle
    case negativeDuration

    var errorDescription: String? {
        switch self {
        case .emptyTitle:
            return "A scene needs a title."
        case .negativeDuration:
            return "Scene duration cannot be negative."
        }
    }
}

enum SceneAssetRole {
    case reference
    case generated
}

/// Persistence and ordering operations for `StoryScene`.
/// Scene ordering is stored via contiguous `orderIndex` values per project.
struct SceneService {
    let context: ModelContext

    /// Creates a scene at the end of `project`, linking characters, optional location,
    /// verbatim prompt texts and asset references.
    @discardableResult
    func createScene(
        in project: Project,
        title: String,
        summary: String = "",
        action: String = "",
        durationSeconds: Double = 0,
        status: SceneStatus = .draft,
        characters: [StoryCharacter] = [],
        location: StoryLocation? = nil,
        promptTexts: [PromptType: String] = [:],
        referenceAssets: [Asset] = [],
        generatedAssets: [Asset] = []
    ) throws -> StoryScene {
        let trimmedTitle = try validatedTitle(title)
        try validateDuration(durationSeconds)

        let nextOrder = (project.scenes.map(\.orderIndex).max() ?? -1) + 1
        let scene = StoryScene(
            title: trimmedTitle,
            orderIndex: nextOrder,
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            status: status
        )
        scene.action = action.trimmingCharacters(in: .whitespacesAndNewlines)
        scene.durationSeconds = durationSeconds

        context.insert(scene)
        project.scenes.append(scene)

        let validCharacters = characters.filter { $0.project?.id == project.id }
        scene.characters = validCharacters
        if let location, location.project?.id == project.id {
            scene.location = location
        }

        for asset in referenceAssets where asset.project?.id == project.id {
            if !scene.referenceAssets.contains(where: { $0.id == asset.id }) {
                scene.referenceAssets.append(asset)
            }
        }
        for asset in generatedAssets where asset.project?.id == project.id {
            if !scene.generatedAssets.contains(where: { $0.id == asset.id }) {
                scene.generatedAssets.append(asset)
            }
        }

        var createdPrompts: [Prompt] = []
        for type in PromptType.allCases {
            // Prompt text is never altered automatically.
            if let rawText = promptTexts[type], !rawText.isEmpty {
                let prompt = makePrompt(for: scene, in: project, type: type, text: rawText)
                createdPrompts.append(prompt)
            }
        }

        normalizeOrder(in: project)
        project.touch()

        do {
            try context.save()
        } catch {
            for prompt in createdPrompts {
                context.delete(prompt)
            }
            context.delete(scene)
            throw error
        }
        return scene
    }

    func updateScene(
        _ scene: StoryScene,
        title: String,
        summary: String,
        action: String,
        durationSeconds: Double,
        status: SceneStatus,
        characters: [StoryCharacter],
        location: StoryLocation?,
        promptTexts: [PromptType: String]
    ) throws {
        let trimmedTitle = try validatedTitle(title)
        try validateDuration(durationSeconds)

        scene.title = trimmedTitle
        scene.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        scene.action = action.trimmingCharacters(in: .whitespacesAndNewlines)
        scene.durationSeconds = durationSeconds
        scene.status = status
        scene.modifiedAt = Date()

        if let project = scene.project {
            scene.characters = characters.filter { $0.project?.id == project.id }
            scene.location = (location?.project?.id == project.id) ? location : nil
            syncPrompts(for: scene, in: project, promptTexts: promptTexts)
            project.touch()
        } else {
            scene.characters = characters
            scene.location = location
        }

        try context.save()
    }

    func updateStatus(_ scene: StoryScene, to status: SceneStatus) throws {
        guard scene.status != status else { return }
        scene.status = status
        scene.modifiedAt = Date()
        scene.project?.touch()
        try context.save()
    }

    /// Moves scenes using SwiftUI `IndexSet` + destination semantics and persists order.
    func moveScenes(in project: Project, from source: IndexSet, to destination: Int) throws {
        var ordered = Self.orderedScenes(in: project)
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, scene) in ordered.enumerated() {
            scene.orderIndex = index
        }
        project.touch()
        try context.save()
    }

    /// Moves a single scene earlier (`offset = -1`) or later (`offset = +1`) within its project.
    func moveScene(_ scene: StoryScene, by offset: Int) throws {
        guard let project = scene.project else { return }
        var ordered = Self.orderedScenes(in: project)
        guard let currentIndex = ordered.firstIndex(where: { $0.id == scene.id }) else { return }
        let targetIndex = max(0, min(ordered.count - 1, currentIndex + offset))
        guard targetIndex != currentIndex else { return }

        let moved = ordered.remove(at: currentIndex)
        ordered.insert(moved, at: targetIndex)
        for (index, item) in ordered.enumerated() {
            item.orderIndex = index
        }
        project.touch()
        try context.save()
    }

    /// Moves `draggedSceneID` onto the position of `targetScene` within the same project.
    func reorderScene(id draggedSceneID: UUID, beforeOrAt targetScene: StoryScene) throws {
        guard let project = targetScene.project else { return }
        var ordered = Self.orderedScenes(in: project)
        guard let fromIndex = ordered.firstIndex(where: { $0.id == draggedSceneID }),
              let toIndex = ordered.firstIndex(where: { $0.id == targetScene.id }),
              fromIndex != toIndex else {
            return
        }

        let moved = ordered.remove(at: fromIndex)
        ordered.insert(moved, at: toIndex)
        for (index, item) in ordered.enumerated() {
            item.orderIndex = index
        }
        project.touch()
        try context.save()
    }

    /// Duplicates a scene right after the original, copying its relationships and prompts
    /// into fresh `Prompt` records and starting the copy in `.draft` status.
    @discardableResult
    func duplicateScene(_ scene: StoryScene) throws -> StoryScene {
        guard let project = scene.project else {
            throw SceneValidationError.emptyTitle
        }

        var ordered = Self.orderedScenes(in: project)
        let sourceIndex = ordered.firstIndex(where: { $0.id == scene.id }) ?? (ordered.count - 1)

        let copy = StoryScene(
            title: "\(scene.title) Copy",
            orderIndex: sourceIndex + 1,
            summary: scene.summary,
            status: .draft
        )
        copy.action = scene.action
        copy.durationSeconds = scene.durationSeconds
        context.insert(copy)
        project.scenes.append(copy)

        copy.characters = scene.characters
        copy.location = scene.location
        copy.referenceAssets = scene.referenceAssets
        copy.generatedAssets = scene.generatedAssets

        for type in PromptType.allCases {
            if let existing = Self.prompt(of: type, in: scene), !existing.text.isEmpty {
                makePrompt(for: copy, in: project, type: type, text: existing.text)
            }
        }

        ordered.insert(copy, at: sourceIndex + 1)
        for (index, item) in ordered.enumerated() {
            item.orderIndex = index
        }
        project.touch()
        try context.save()
        return copy
    }

    func attachAssets(_ assets: [Asset], to scene: StoryScene, role: SceneAssetRole) throws {
        var didChange = false
        for asset in assets {
            switch role {
            case .reference:
                if !scene.referenceAssets.contains(where: { $0.id == asset.id }) {
                    scene.referenceAssets.append(asset)
                    didChange = true
                }
            case .generated:
                if !scene.generatedAssets.contains(where: { $0.id == asset.id }) {
                    scene.generatedAssets.append(asset)
                    didChange = true
                }
            }
        }
        guard didChange else { return }
        scene.modifiedAt = Date()
        scene.project?.touch()
        try context.save()
    }

    func detachAsset(_ asset: Asset, from scene: StoryScene, role: SceneAssetRole) throws {
        switch role {
        case .reference:
            scene.referenceAssets.removeAll { $0.id == asset.id }
        case .generated:
            scene.generatedAssets.removeAll { $0.id == asset.id }
        }
        scene.modifiedAt = Date()
        scene.project?.touch()
        try context.save()
    }

    /// Deletes the scene while preserving its prompts and assets in the project,
    /// then renumbers remaining scenes contiguously.
    func deleteScene(_ scene: StoryScene) throws {
        let project = scene.project
        context.delete(scene)
        if let project {
            let remaining = Self.orderedScenes(in: project).filter { $0.id != scene.id && !$0.isDeleted }
            for (index, item) in remaining.enumerated() {
                item.orderIndex = index
            }
            project.touch()
        }
        try context.save()
    }

    static func orderedScenes(in project: Project) -> [StoryScene] {
        project.scenes.sorted {
            if $0.orderIndex != $1.orderIndex {
                return $0.orderIndex < $1.orderIndex
            }
            if $0.createdAt != $1.createdAt {
                return $0.createdAt < $1.createdAt
            }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    static func prompt(of type: PromptType, in scene: StoryScene) -> Prompt? {
        scene.prompts
            .filter { $0.type == type }
            .sorted { $0.modifiedAt > $1.modifiedAt }
            .first
    }

    private func syncPrompts(for scene: StoryScene, in project: Project, promptTexts: [PromptType: String]) {
        for type in PromptType.allCases {
            guard let newText = promptTexts[type] else { continue }
            if let existing = Self.prompt(of: type, in: scene) {
                guard existing.text != newText else { continue }
                existing.text = newText
                existing.modifiedAt = Date()
                let nextVersion = (existing.versions.map(\.versionNumber).max() ?? 0) + 1
                let snapshot = PromptVersion(versionNumber: nextVersion, text: newText)
                context.insert(snapshot)
                existing.versions.append(snapshot)
            } else if !newText.isEmpty {
                makePrompt(for: scene, in: project, type: type, text: newText)
            }
        }
    }

    @discardableResult
    private func makePrompt(for scene: StoryScene, in project: Project, type: PromptType, text: String) -> Prompt {
        let prompt = Prompt(
            title: "\(scene.title) — \(type.title)",
            type: type,
            text: text
        )
        context.insert(prompt)
        project.prompts.append(prompt)
        scene.prompts.append(prompt)

        let v1 = PromptVersion(versionNumber: 1, text: text)
        context.insert(v1)
        prompt.versions.append(v1)
        return prompt
    }

    private func normalizeOrder(in project: Project) {
        let ordered = Self.orderedScenes(in: project)
        for (index, item) in ordered.enumerated() {
            item.orderIndex = index
        }
    }

    private func validatedTitle(_ title: String) throws -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SceneValidationError.emptyTitle
        }
        return trimmed
    }

    private func validateDuration(_ seconds: Double) throws {
        guard seconds >= 0, seconds.isFinite else {
            throw SceneValidationError.negativeDuration
        }
    }
}
