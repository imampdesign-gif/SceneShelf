import Foundation
import SwiftData
import AppKit
import UniformTypeIdentifiers

enum ProjectImportError: LocalizedError {
    case unsupportedSchema(Int)
    case emptyProjectName

    var errorDescription: String? {
        switch self {
        case .unsupportedSchema(let version):
            return "SceneShelf cannot import schema version \(version)."
        case .emptyProjectName:
            return "The exported JSON file does not contain a valid project name."
        }
    }
}

struct ProjectImportResult {
    let project: Project
    let totalAssetCount: Int
    let missingAssetCount: Int
}

/// Imports a `ProjectExportPayload` JSON file (created by either macOS or Windows SceneShelf)
/// as a fresh project with newly generated UUIDs and preserved relationships.
struct ImportService {
    let context: ModelContext

    @MainActor
    static func pickJSONFile() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Import Project (JSON)"
        panel.message = "Select a SceneShelf .json export file from macOS or Windows."
        panel.prompt = "Import"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    func importProject(from fileURL: URL) throws -> ProjectImportResult {
        let data = try SecurityBookmarkService.withSecurityScopedAccess(to: fileURL) { url in
            try Data(contentsOf: url)
        }
        return try importProject(from: data)
    }

    func importProject(from jsonData: Data) throws -> ProjectImportResult {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(ProjectExportPayload.self, from: jsonData)
        return try importPayload(payload)
    }

    func importPayload(_ payload: ProjectExportPayload) throws -> ProjectImportResult {
        guard payload.schemaVersion == 1 else {
            throw ProjectImportError.unsupportedSchema(payload.schemaVersion)
        }
        let rawName = payload.project.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawName.isEmpty else {
            throw ProjectImportError.emptyProjectName
        }

        let existingProjects = try context.fetch(FetchDescriptor<Project>())
        let hasDuplicateName = existingProjects.contains {
            $0.name.compare(rawName, options: .caseInsensitive) == .orderedSame
        }
        let finalName = hasDuplicateName ? "\(rawName) (Imported)" : rawName

        let project = Project(name: finalName, summary: payload.project.summary, status: payload.project.status)
        project.createdAt = payload.project.createdAt
        project.modifiedAt = Date()
        context.insert(project)

        do {
            // 1. Assets (imported as unverified references until user relinks inside sandbox)
            var assetMap: [UUID: Asset] = [:]
            for item in payload.assets {
                let asset = Asset(
                    fileName: item.fileName,
                    fileExtension: item.fileExtension,
                    kind: item.kind,
                    fileSize: item.fileSize,
                    bookmarkData: nil,
                    lastKnownPath: item.lastKnownPath
                )
                asset.isMissing = true
                asset.lastVerifiedAt = nil
                asset.createdAt = item.createdAt
                context.insert(asset)
                project.assets.append(asset)
                assetMap[item.id] = asset
            }

            // 2. Characters
            var characterMap: [UUID: StoryCharacter] = [:]
            for item in payload.characters {
                let character = StoryCharacter(
                    name: item.name,
                    appearance: item.appearance,
                    clothing: item.clothing,
                    notes: item.notes
                )
                character.createdAt = item.createdAt
                character.modifiedAt = item.modifiedAt
                context.insert(character)
                project.characters.append(character)
                for assetID in item.referenceAssetIDs {
                    if let asset = assetMap[assetID], asset.kind == .image {
                        character.referenceAssets.append(asset)
                    }
                }
                characterMap[item.id] = character
            }

            // 3. Locations
            var locationMap: [UUID: StoryLocation] = [:]
            for item in payload.locations {
                let location = StoryLocation(
                    name: item.name,
                    summary: item.summary,
                    environment: item.environment,
                    lighting: item.lighting
                )
                location.createdAt = item.createdAt
                location.modifiedAt = item.modifiedAt
                context.insert(location)
                project.locations.append(location)
                for assetID in item.referenceAssetIDs {
                    if let asset = assetMap[assetID], asset.kind == .image {
                        location.referenceAssets.append(asset)
                    }
                }
                locationMap[item.id] = location
            }

            // 4. Scenes (ordered by orderIndex)
            var sceneMap: [UUID: StoryScene] = [:]
            let orderedScenes = payload.scenes.sorted { $0.orderIndex < $1.orderIndex }
            for (index, item) in orderedScenes.enumerated() {
                let scene = StoryScene(
                    title: item.title,
                    orderIndex: index,
                    summary: item.summary,
                    status: item.status
                )
                scene.action = item.action
                scene.durationSeconds = item.durationSeconds
                scene.createdAt = item.createdAt
                scene.modifiedAt = item.modifiedAt
                context.insert(scene)
                project.scenes.append(scene)

                for charID in item.characterIDs {
                    if let character = characterMap[charID] {
                        scene.characters.append(character)
                    }
                }
                if let locID = item.locationID, let location = locationMap[locID] {
                    scene.location = location
                }
                for assetID in item.referenceAssetIDs {
                    if let asset = assetMap[assetID] {
                        scene.referenceAssets.append(asset)
                    }
                }
                for assetID in item.generatedAssetIDs {
                    if let asset = assetMap[assetID] {
                        scene.generatedAssets.append(asset)
                    }
                }
                sceneMap[item.id] = scene
            }

            // 5. Prompts & Versions (verbatim)
            for item in payload.prompts {
                let prompt = Prompt(title: item.title, type: item.type, text: item.text)
                prompt.createdAt = item.createdAt
                prompt.modifiedAt = item.modifiedAt
                context.insert(prompt)
                project.prompts.append(prompt)

                if let sceneID = item.sceneID, let scene = sceneMap[sceneID] {
                    scene.prompts.append(prompt)
                }

                for v in item.versions.sorted(by: { $0.versionNumber < $1.versionNumber }) {
                    let version = PromptVersion(versionNumber: v.versionNumber, text: v.text)
                    version.createdAt = v.createdAt
                    context.insert(version)
                    prompt.versions.append(version)
                }
            }

            try context.save()
            return ProjectImportResult(
                project: project,
                totalAssetCount: payload.assets.count,
                missingAssetCount: payload.assets.count
            )
        } catch {
            context.delete(project)
            throw error
        }
    }
}
