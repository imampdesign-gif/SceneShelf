import Foundation
import SwiftData
import UniformTypeIdentifiers

enum ExportFormat: String, CaseIterable, Identifiable {
    case json
    case markdown
    case zip

    var id: String { rawValue }

    var title: String {
        switch self {
        case .json: return "JSON (.json)"
        case .markdown: return "Markdown (.md)"
        case .zip: return "ZIP Package (.zip)"
        }
    }

    var summary: String {
        switch self {
        case .json:
            return "Structured project data preserving IDs, scene order, prompt versions, asset metadata and missing-file status."
        case .markdown:
            return "Human-readable production sheet with characters, locations, ordered scenes, prompts and missing-file report."
        case .zip:
            return "Bundle containing project.json, project.md and asset-references-report.md. Original media files are not included."
        }
    }

    var fileExtension: String {
        switch self {
        case .json: return "json"
        case .markdown: return "md"
        case .zip: return "zip"
        }
    }

    var contentType: UTType {
        switch self {
        case .json: return .json
        case .markdown: return UTType(filenameExtension: "md") ?? .plainText
        case .zip: return .zip
        }
    }
}

/// Complete, relationship-preserving export snapshot of a `Project`.
struct ProjectExportPayload: Codable, Sendable {
    struct CoverInfo: Codable, Sendable {
        let status: String
        let fileName: String?
        let lastKnownPath: String?
    }

    struct ProjectInfo: Codable, Sendable {
        let id: UUID
        let name: String
        let summary: String
        let status: ProjectStatus
        let createdAt: Date
        let modifiedAt: Date
        let coverImage: CoverInfo
    }

    struct CharacterExport: Codable, Sendable {
        let id: UUID
        let name: String
        let appearance: String
        let clothing: String
        let notes: String
        let createdAt: Date
        let modifiedAt: Date
        let referenceAssetIDs: [UUID]
        let linkedSceneIDs: [UUID]
    }

    struct LocationExport: Codable, Sendable {
        let id: UUID
        let name: String
        let summary: String
        let environment: String
        let lighting: String
        let createdAt: Date
        let modifiedAt: Date
        let referenceAssetIDs: [UUID]
        let linkedSceneIDs: [UUID]
    }

    struct SceneExport: Codable, Sendable {
        let id: UUID
        let sceneNumber: Int
        let orderIndex: Int
        let title: String
        let summary: String
        let action: String
        let durationSeconds: Double
        let status: SceneStatus
        let createdAt: Date
        let modifiedAt: Date
        let characterIDs: [UUID]
        let locationID: UUID?
        let promptIDs: [UUID]
        let referenceAssetIDs: [UUID]
        let generatedAssetIDs: [UUID]
    }

    struct PromptVersionExport: Codable, Sendable {
        let id: UUID
        let versionNumber: Int
        let text: String
        let createdAt: Date
    }

    struct PromptExport: Codable, Sendable {
        let id: UUID
        let title: String
        let type: PromptType
        let text: String
        let sceneID: UUID?
        let createdAt: Date
        let modifiedAt: Date
        let versions: [PromptVersionExport]
    }

    struct AssetExport: Codable, Sendable {
        let id: UUID
        let fileName: String
        let fileExtension: String
        let kind: AssetKind
        let fileSize: Int64
        let lastKnownPath: String
        let isMissing: Bool
        let availability: String
        let lastVerifiedAt: Date?
        let createdAt: Date
        let referencedBySceneIDs: [UUID]
        let generatedForSceneIDs: [UUID]
        let referencedByCharacterIDs: [UUID]
        let referencedByLocationIDs: [UUID]
    }

    struct MissingFileEntry: Codable, Sendable {
        let assetID: UUID
        let fileName: String
        let kind: AssetKind
        let lastKnownPath: String
        let usedBy: [String]
    }

    struct MissingFilesSummary: Codable, Sendable {
        let totalAssetReferences: Int
        let availableCount: Int
        let missingCount: Int
        let coverImageMissing: Bool
        let includesOriginalMediaFiles: Bool
        let missingAssets: [MissingFileEntry]
    }

    let schemaVersion: Int
    let exportedAt: Date
    let appVersion: String
    let mediaStorageNotice: String
    let project: ProjectInfo
    let characters: [CharacterExport]
    let locations: [LocationExport]
    let scenes: [SceneExport]
    let prompts: [PromptExport]
    let assets: [AssetExport]
    let missingFilesSummary: MissingFilesSummary
}

enum ExportError: LocalizedError {
    case encodingFailed
    case zipCreationFailed(String)

    var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "SceneShelf couldn't encode the project export."
        case .zipCreationFailed(let reason):
            return "SceneShelf couldn't create the ZIP archive. \(reason)"
        }
    }
}

/// Builds and writes JSON, Markdown and ZIP project exports without ever copying
/// or claiming to bundle the user's original media files.
struct ExportService {
    static let mediaStorageNotice = "SceneShelf stores file references only. Original media files remain in their original locations on disk and are NOT included in this export."

    let context: ModelContext

    /// Builds a verified export snapshot of `project`, checking current file availability
    /// for the cover image and all asset references first.
    func buildPayload(for project: Project, exportedAt: Date = Date()) throws -> ProjectExportPayload {
        if !project.assets.isEmpty {
            try AssetService(context: context).verifyAssets(project.assets)
        }

        let coverInfo = resolveCoverInfo(for: project)
        let orderedScenes = SceneService.orderedScenes(in: project)
        let sceneOrderLookup = Dictionary(uniqueKeysWithValues: orderedScenes.map { ($0.id, $0.orderIndex) })

        let sortedCharacters = project.characters.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        let sortedLocations = project.locations.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        let sortedPrompts = project.prompts.sorted {
            if $0.title != $1.title {
                return $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
            return $0.createdAt < $1.createdAt
        }
        let sortedAssets = project.assets.sorted {
            $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending
        }

        let characterExports = sortedCharacters.map { character in
            let linkedSceneIDs = character.scenes
                .sorted { (sceneOrderLookup[$0.id] ?? Int.max) < (sceneOrderLookup[$1.id] ?? Int.max) }
                .map(\.id)
            return ProjectExportPayload.CharacterExport(
                id: character.id,
                name: character.name,
                appearance: character.appearance,
                clothing: character.clothing,
                notes: character.notes,
                createdAt: character.createdAt,
                modifiedAt: character.modifiedAt,
                referenceAssetIDs: character.referenceAssets.map(\.id),
                linkedSceneIDs: linkedSceneIDs
            )
        }

        let locationExports = sortedLocations.map { location in
            let linkedSceneIDs = location.scenes
                .sorted { (sceneOrderLookup[$0.id] ?? Int.max) < (sceneOrderLookup[$1.id] ?? Int.max) }
                .map(\.id)
            return ProjectExportPayload.LocationExport(
                id: location.id,
                name: location.name,
                summary: location.summary,
                environment: location.environment,
                lighting: location.lighting,
                createdAt: location.createdAt,
                modifiedAt: location.modifiedAt,
                referenceAssetIDs: location.referenceAssets.map(\.id),
                linkedSceneIDs: linkedSceneIDs
            )
        }

        let sceneExports = orderedScenes.map { scene in
            ProjectExportPayload.SceneExport(
                id: scene.id,
                sceneNumber: scene.sceneNumber,
                orderIndex: scene.orderIndex,
                title: scene.title,
                summary: scene.summary,
                action: scene.action,
                durationSeconds: scene.durationSeconds,
                status: scene.status,
                createdAt: scene.createdAt,
                modifiedAt: scene.modifiedAt,
                characterIDs: scene.characters
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                    .map(\.id),
                locationID: scene.location?.id,
                promptIDs: scene.prompts
                    .sorted { $0.typeRaw < $1.typeRaw }
                    .map(\.id),
                referenceAssetIDs: scene.referenceAssets.map(\.id),
                generatedAssetIDs: scene.generatedAssets.map(\.id)
            )
        }

        let promptExports = sortedPrompts.map { prompt in
            let orderedVersions = prompt.versions
                .sorted { $0.versionNumber < $1.versionNumber }
                .map {
                    ProjectExportPayload.PromptVersionExport(
                        id: $0.id,
                        versionNumber: $0.versionNumber,
                        text: $0.text,
                        createdAt: $0.createdAt
                    )
                }
            return ProjectExportPayload.PromptExport(
                id: prompt.id,
                title: prompt.title,
                type: prompt.type,
                text: prompt.text,
                sceneID: prompt.scene?.id,
                createdAt: prompt.createdAt,
                modifiedAt: prompt.modifiedAt,
                versions: orderedVersions
            )
        }

        let assetExports = sortedAssets.map { asset in
            ProjectExportPayload.AssetExport(
                id: asset.id,
                fileName: asset.fileName,
                fileExtension: asset.fileExtension,
                kind: asset.kind,
                fileSize: asset.fileSize,
                lastKnownPath: asset.lastKnownPath,
                isMissing: asset.isMissing,
                availability: asset.isMissing ? "missing" : "available",
                lastVerifiedAt: asset.lastVerifiedAt,
                createdAt: asset.createdAt,
                referencedBySceneIDs: asset.referencedByScenes.map(\.id),
                generatedForSceneIDs: asset.generatedForScenes.map(\.id),
                referencedByCharacterIDs: asset.referencedByCharacters.map(\.id),
                referencedByLocationIDs: asset.referencedByLocations.map(\.id)
            )
        }

        let missingAssets = sortedAssets.filter(\.isMissing).map { asset in
            ProjectExportPayload.MissingFileEntry(
                assetID: asset.id,
                fileName: asset.fileName,
                kind: asset.kind,
                lastKnownPath: asset.lastKnownPath,
                usedBy: describeUsage(of: asset)
            )
        }

        let summary = ProjectExportPayload.MissingFilesSummary(
            totalAssetReferences: sortedAssets.count,
            availableCount: sortedAssets.count - missingAssets.count,
            missingCount: missingAssets.count,
            coverImageMissing: coverInfo.status == "missing",
            includesOriginalMediaFiles: false,
            missingAssets: missingAssets
        )

        return ProjectExportPayload(
            schemaVersion: 1,
            exportedAt: exportedAt,
            appVersion: AppInfo.versionString,
            mediaStorageNotice: Self.mediaStorageNotice,
            project: ProjectExportPayload.ProjectInfo(
                id: project.id,
                name: project.name,
                summary: project.summary,
                status: project.status,
                createdAt: project.createdAt,
                modifiedAt: project.modifiedAt,
                coverImage: coverInfo
            ),
            characters: characterExports,
            locations: locationExports,
            scenes: sceneExports,
            prompts: promptExports,
            assets: assetExports,
            missingFilesSummary: summary
        )
    }

    func encodeJSON(from payload: ProjectExportPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    func renderMarkdown(from payload: ProjectExportPayload) -> String {
        let assetsByID = Dictionary(uniqueKeysWithValues: payload.assets.map { ($0.id, $0) })
        let charactersByID = Dictionary(uniqueKeysWithValues: payload.characters.map { ($0.id, $0) })
        let locationsByID = Dictionary(uniqueKeysWithValues: payload.locations.map { ($0.id, $0) })
        let promptsByID = Dictionary(uniqueKeysWithValues: payload.prompts.map { ($0.id, $0) })
        let scenesByID = Dictionary(uniqueKeysWithValues: payload.scenes.map { ($0.id, $0) })

        var lines: [String] = []
        lines.append("# \(payload.project.name)")
        lines.append("")
        lines.append("- **Status:** \(payload.project.status.title)")
        lines.append("- **Created:** \(payload.project.createdAt.ISO8601Format())")
        lines.append("- **Last Modified:** \(payload.project.modifiedAt.ISO8601Format())")
        lines.append("- **Exported:** \(payload.exportedAt.ISO8601Format())")
        lines.append("")
        lines.append("> **Media Reference Notice:** \(payload.mediaStorageNotice)")
        lines.append("")

        if !payload.project.summary.isEmpty {
            lines.append("## Description")
            lines.append("")
            lines.append(payload.project.summary)
            lines.append("")
        }

        // Missing files section
        lines.append("## Asset Availability & Missing Files")
        lines.append("")
        lines.append("- **Total Asset References:** \(payload.missingFilesSummary.totalAssetReferences)")
        lines.append("- **Available:** \(payload.missingFilesSummary.availableCount)")
        lines.append("- **Missing / Unavailable:** \(payload.missingFilesSummary.missingCount)")
        lines.append("- **Original Media Included in Export:** No")
        if payload.project.coverImage.status == "missing" {
            let coverName = payload.project.coverImage.fileName ?? "Cover Image"
            lines.append("- **Project Cover Image:** MISSING (`\(coverName)` — \(payload.project.coverImage.lastKnownPath ?? "unknown path"))")
        }
        lines.append("")

        if !payload.missingFilesSummary.missingAssets.isEmpty {
            for missing in payload.missingFilesSummary.missingAssets {
                let usage = missing.usedBy.isEmpty ? "Unlinked" : missing.usedBy.joined(separator: ", ")
                lines.append("- **MISSING:** `\(missing.fileName)` (\(missing.kind.title)) — Last path: `\(missing.lastKnownPath)` — Used by: \(usage)")
            }
            lines.append("")
        }

        // Characters
        lines.append("## Characters (\(payload.characters.count))")
        lines.append("")
        if payload.characters.isEmpty {
            lines.append("_No characters defined._")
            lines.append("")
        } else {
            for character in payload.characters {
                lines.append("### \(character.name)")
                lines.append("")
                if !character.appearance.isEmpty { lines.append("- **Physical Appearance:** \(character.appearance)") }
                if !character.clothing.isEmpty { lines.append("- **Clothing:** \(character.clothing)") }
                if !character.notes.isEmpty { lines.append("- **Notes:** \(character.notes)") }
                let sceneLabels = character.linkedSceneIDs.compactMap { id in
                    scenesByID[id].map { "Scene \($0.sceneNumber): \($0.title)" }
                }
                if !sceneLabels.isEmpty {
                    lines.append("- **Linked Scenes:** \(sceneLabels.joined(separator: ", "))")
                }
                let refLabels = character.referenceAssetIDs.compactMap { assetsByID[$0] }.map(formatAssetRef)
                if !refLabels.isEmpty {
                    lines.append("- **Reference Images:** \(refLabels.joined(separator: ", "))")
                }
                lines.append("")
            }
        }

        // Locations
        lines.append("## Locations (\(payload.locations.count))")
        lines.append("")
        if payload.locations.isEmpty {
            lines.append("_No locations defined._")
            lines.append("")
        } else {
            for location in payload.locations {
                lines.append("### \(location.name)")
                lines.append("")
                if !location.summary.isEmpty { lines.append("- **Description:** \(location.summary)") }
                if !location.environment.isEmpty { lines.append("- **Environment:** \(location.environment)") }
                if !location.lighting.isEmpty { lines.append("- **Lighting & Atmosphere:** \(location.lighting)") }
                let sceneLabels = location.linkedSceneIDs.compactMap { id in
                    scenesByID[id].map { "Scene \($0.sceneNumber): \($0.title)" }
                }
                if !sceneLabels.isEmpty {
                    lines.append("- **Linked Scenes:** \(sceneLabels.joined(separator: ", "))")
                }
                let refLabels = location.referenceAssetIDs.compactMap { assetsByID[$0] }.map(formatAssetRef)
                if !refLabels.isEmpty {
                    lines.append("- **Reference Images:** \(refLabels.joined(separator: ", "))")
                }
                lines.append("")
            }
        }

        // Ordered Scenes
        lines.append("## Scenes (\(payload.scenes.count))")
        lines.append("")
        if payload.scenes.isEmpty {
            lines.append("_No scenes defined._")
            lines.append("")
        } else {
            for scene in payload.scenes {
                lines.append("### Scene \(scene.sceneNumber): \(scene.title)")
                lines.append("")
                lines.append("- **Status:** \(scene.status.title)")
                if scene.durationSeconds > 0 {
                    lines.append("- **Duration:** \(SceneDurationFormatter.format(scene.durationSeconds))")
                }
                if let locID = scene.locationID, let loc = locationsByID[locID] {
                    lines.append("- **Location:** \(loc.name)")
                }
                let charNames = scene.characterIDs.compactMap { charactersByID[$0]?.name }
                if !charNames.isEmpty {
                    lines.append("- **Characters:** \(charNames.joined(separator: ", "))")
                }
                if !scene.summary.isEmpty { lines.append("- **Description:** \(scene.summary)") }
                if !scene.action.isEmpty { lines.append("- **Action / Movement:** \(scene.action)") }

                let scenePrompts = scene.promptIDs.compactMap { promptsByID[$0] }
                for prompt in scenePrompts where !prompt.text.isEmpty {
                    lines.append("- **\(prompt.type.title):**")
                    lines.append("")
                    lines.append("```text")
                    lines.append(prompt.text)
                    lines.append("```")
                }

                let refLabels = scene.referenceAssetIDs.compactMap { assetsByID[$0] }.map(formatAssetRef)
                if !refLabels.isEmpty {
                    lines.append("- **Reference Assets:** \(refLabels.joined(separator: ", "))")
                }
                let genLabels = scene.generatedAssetIDs.compactMap { assetsByID[$0] }.map(formatAssetRef)
                if !genLabels.isEmpty {
                    lines.append("- **Generated Assets:** \(genLabels.joined(separator: ", "))")
                }
                lines.append("")
            }
        }

        // Project-wide / unlinked prompts
        let projectWidePrompts = payload.prompts.filter { $0.sceneID == nil }
        if !projectWidePrompts.isEmpty {
            lines.append("## Project-Wide Prompts (\(projectWidePrompts.count))")
            lines.append("")
            for prompt in projectWidePrompts {
                lines.append("### \(prompt.title) (\(prompt.type.title))")
                lines.append("")
                if !prompt.text.isEmpty {
                    lines.append("```text")
                    lines.append(prompt.text)
                    lines.append("```")
                    lines.append("")
                }
            }
        }

        // Assets inventory
        lines.append("## Asset References Inventory (\(payload.assets.count))")
        lines.append("")
        if payload.assets.isEmpty {
            lines.append("_No asset references linked._")
            lines.append("")
        } else {
            for asset in payload.assets {
                let status = asset.isMissing ? "MISSING" : "Available"
                lines.append("- `\(asset.fileName)` (\(asset.kind.title), \(DisplayText.formattedFileSize(asset.fileSize)), **\(status)**) — `\(asset.lastKnownPath)`")
            }
            lines.append("")
        }

        return lines.joined(separator: "\n")
    }

    func renderAssetReport(from payload: ProjectExportPayload) -> String {
        var lines: [String] = []
        lines.append("# Asset References Report — \(payload.project.name)")
        lines.append("")
        lines.append("> \(payload.mediaStorageNotice)")
        lines.append("")
        lines.append("- **Exported:** \(payload.exportedAt.ISO8601Format())")
        lines.append("- **Total References:** \(payload.missingFilesSummary.totalAssetReferences)")
        lines.append("- **Available:** \(payload.missingFilesSummary.availableCount)")
        lines.append("- **Missing / Unavailable:** \(payload.missingFilesSummary.missingCount)")
        lines.append("- **Original Media Included:** No")
        lines.append("")

        if payload.project.coverImage.status == "missing" {
            lines.append("## Missing Project Cover")
            lines.append("")
            lines.append("- File: `\(payload.project.coverImage.fileName ?? "Unknown")`")
            lines.append("- Last Path: `\(payload.project.coverImage.lastKnownPath ?? "Unknown")`")
            lines.append("")
        }

        if !payload.missingFilesSummary.missingAssets.isEmpty {
            lines.append("## Missing or Unavailable Files")
            lines.append("")
            for entry in payload.missingFilesSummary.missingAssets {
                let used = entry.usedBy.isEmpty ? "Unlinked" : entry.usedBy.joined(separator: ", ")
                lines.append("- `\(entry.fileName)` (\(entry.kind.title)) — Last known path: `\(entry.lastKnownPath)` — Used by: \(used)")
            }
            lines.append("")
        }

        lines.append("## All Referenced Files")
        lines.append("")
        if payload.assets.isEmpty {
            lines.append("_No asset references in this project._")
        } else {
            for asset in payload.assets {
                let state = asset.isMissing ? "MISSING" : "Available"
                lines.append("- [\(state)] `\(asset.fileName)` (\(asset.kind.title), \(DisplayText.formattedFileSize(asset.fileSize))) — `\(asset.lastKnownPath)`")
            }
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    /// Exports `project` to `destinationURL` in the chosen `ExportFormat`.
    @discardableResult
    func exportProject(_ project: Project, format: ExportFormat, to destinationURL: URL) throws -> ProjectExportPayload {
        let payload = try buildPayload(for: project)

        switch format {
        case .json:
            let data = try encodeJSON(from: payload)
            try writeData(data, to: destinationURL)
        case .markdown:
            let markdown = renderMarkdown(from: payload)
            guard let data = markdown.data(using: .utf8) else {
                throw ExportError.encodingFailed
            }
            try writeData(data, to: destinationURL)
        case .zip:
            try writeZIPPackage(payload: payload, projectName: project.name, to: destinationURL)
        }

        return payload
    }

    private func writeZIPPackage(payload: ProjectExportPayload, projectName: String, to destinationURL: URL) throws {
        let fm = FileManager.default
        let stagingRoot = fm.temporaryDirectory.appending(path: "SceneShelfExport-\(UUID().uuidString)", directoryHint: .isDirectory)
        let folderName = Self.sanitizedFileName(projectName)
        let packageDir = stagingRoot.appending(path: folderName, directoryHint: .isDirectory)

        defer {
            try? fm.removeItem(at: stagingRoot)
        }

        try fm.createDirectory(at: packageDir, withIntermediateDirectories: true)

        let jsonData = try encodeJSON(from: payload)
        try jsonData.write(to: packageDir.appending(path: "project.json"), options: .atomic)

        guard let mdData = renderMarkdown(from: payload).data(using: .utf8),
              let reportData = renderAssetReport(from: payload).data(using: .utf8) else {
            throw ExportError.encodingFailed
        }
        try mdData.write(to: packageDir.appending(path: "project.md"), options: .atomic)
        try reportData.write(to: packageDir.appending(path: "asset-references-report.md"), options: .atomic)

        var coordinatorError: NSError?
        var writeError: Error?

        let coordinator = NSFileCoordinator()
        coordinator.coordinate(readingItemAt: packageDir, options: .forUploading, error: &coordinatorError) { zippedURL in
            do {
                let zipData = try Data(contentsOf: zippedURL)
                try writeData(zipData, to: destinationURL)
            } catch {
                writeError = error
            }
        }

        if let coordinatorError {
            throw ExportError.zipCreationFailed(coordinatorError.localizedDescription)
        }
        if let writeError {
            throw writeError
        }
    }

    private func writeData(_ data: Data, to destinationURL: URL) throws {
        let didStart = destinationURL.startAccessingSecurityScopedResource()
        defer {
            if didStart { destinationURL.stopAccessingSecurityScopedResource() }
        }
        try data.write(to: destinationURL, options: .atomic)
    }

    private func resolveCoverInfo(for project: Project) -> ProjectExportPayload.CoverInfo {
        guard let data = project.coverBookmarkData else {
            return ProjectExportPayload.CoverInfo(status: "none", fileName: nil, lastKnownPath: nil)
        }
        switch SecurityBookmarkService.resolveBookmark(data) {
        case .resolved(let url, let refreshed):
            if let refreshed {
                project.coverBookmarkData = refreshed
                try? context.save()
            }
            return ProjectExportPayload.CoverInfo(
                status: "available",
                fileName: url.lastPathComponent,
                lastKnownPath: url.path(percentEncoded: false)
            )
        case .missing(let name, let path):
            return ProjectExportPayload.CoverInfo(status: "missing", fileName: name, lastKnownPath: path)
        case .failed:
            let meta = SecurityBookmarkService.metadata(fromBookmarkData: data)
            return ProjectExportPayload.CoverInfo(status: "missing", fileName: meta.name, lastKnownPath: meta.path)
        }
    }

    private func describeUsage(of asset: Asset) -> [String] {
        var labels: [String] = []
        for scene in asset.referencedByScenes {
            labels.append("Scene \(scene.sceneNumber) (Ref)")
        }
        for scene in asset.generatedForScenes {
            labels.append("Scene \(scene.sceneNumber) (Generated)")
        }
        for character in asset.referencedByCharacters {
            labels.append("Character: \(character.name)")
        }
        for location in asset.referencedByLocations {
            labels.append("Location: \(location.name)")
        }
        return labels
    }

    private func formatAssetRef(_ asset: ProjectExportPayload.AssetExport) -> String {
        asset.isMissing ? "`\(asset.fileName)` [MISSING]" : "`\(asset.fileName)`"
    }

    static func sanitizedFileName(_ raw: String) -> String {
        let invalid = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let cleaned = raw
            .components(separatedBy: invalid)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "SceneShelf-Project" : cleaned
    }
}
