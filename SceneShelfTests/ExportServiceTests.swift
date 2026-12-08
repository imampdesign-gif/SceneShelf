import XCTest
import SwiftData
@testable import SceneShelf

final class ExportServiceTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        container = try AppModelContainer.makeInMemory()
        context = ModelContext(container)
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appending(path: "SceneShelfPhase7Tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
        context = nil
        container = nil
    }

    private func writeTinyPNG(named fileName: String) throws -> URL {
        let base64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
        let data = try XCTUnwrap(Data(base64Encoded: base64))
        let url = temporaryDirectory.appending(path: fileName, directoryHint: .notDirectory)
        try data.write(to: url)
        return url
    }

    private func makeSampleProject(deleteSecondAsset: Bool) throws -> Project {
        let coverURL = try writeTinyPNG(named: "cover.png")
        let coverBookmark = try SecurityBookmarkService.createReadOnlyBookmark(for: coverURL)
        let project = try ProjectService(context: context).createProject(
            name: "Neon Harbor",
            summary: "Cyberpunk short film",
            status: .inProgress,
            coverBookmarkData: coverBookmark
        )

        let charImg = try writeTinyPNG(named: "mira.png")
        let missingClip = try writeTinyPNG(named: "missing-shot.png")
        let assetService = AssetService(context: context)
        let assets = try assetService.importMediaReferences(urls: [charImg, missingClip], into: project)
        let availableAsset = assets[0]
        let missingAsset = assets[1]

        let mira = try CharacterService(context: context).createCharacter(
            in: project,
            name: "Mira",
            appearance: "Silver hair",
            clothing: "Dark coat",
            referenceAssets: [availableAsset]
        )
        let pier = try LocationService(context: context).createLocation(
            in: project,
            name: "Pier 9",
            environment: "Wet docks",
            lighting: "Neon fog"
        )

        let sceneService = SceneService(context: context)
        let s1 = try sceneService.createScene(
            in: project,
            title: "Arrival",
            summary: "Mira walks onto the pier",
            durationSeconds: 5,
            status: .ready,
            characters: [mira],
            location: pier,
            promptTexts: [.image: "Wide shot of Mira at Pier 9"],
            referenceAssets: [availableAsset],
            generatedAssets: [missingAsset]
        )
        let s2 = try sceneService.createScene(
            in: project,
            title: "Close Up",
            summary: "Mira looks out to sea",
            durationSeconds: 4,
            status: .draft,
            characters: [mira],
            location: pier
        )
        // Reorder so Close Up is Scene 1 and Arrival is Scene 2
        try sceneService.moveScene(s2, by: -1)
        _ = s1

        // Add an extra prompt version to verify version history export
        if let prompt = SceneService.prompt(of: .image, in: s1) {
            try PromptService(context: context).savePrompt(
                prompt,
                title: prompt.title,
                type: .image,
                scene: s1,
                text: "Wide shot of Mira at Pier 9, volumetric rain"
            )
        }

        if deleteSecondAsset {
            try FileManager.default.removeItem(at: missingClip)
        }

        return project
    }

    func testJSONExportPreservesRelationshipsOrderAndMissingFiles() throws {
        let project = try makeSampleProject(deleteSecondAsset: true)
        let outURL = temporaryDirectory.appending(path: "neon-harbor.json")

        let exportService = ExportService(context: context)
        let payload = try exportService.exportProject(project, format: .json, to: outURL)

        let jsonData = try Data(contentsOf: outURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(ProjectExportPayload.self, from: jsonData)

        XCTAssertEqual(decoded.project.id, project.id)
        XCTAssertEqual(decoded.project.name, "Neon Harbor")
        XCTAssertEqual(decoded.project.coverImage.status, "available")

        // Verify persistent scene ordering was preserved
        XCTAssertEqual(decoded.scenes.map(\.title), ["Close Up", "Arrival"])
        XCTAssertEqual(decoded.scenes.map(\.sceneNumber), [1, 2])
        XCTAssertEqual(decoded.scenes[1].characterIDs.count, 1)
        XCTAssertEqual(decoded.scenes[1].locationID, decoded.locations.first?.id)

        // Verify prompt versions exported
        XCTAssertEqual(decoded.prompts.first?.versions.map(\.versionNumber), [1, 2])

        // Verify missing-file reporting & non-inclusion notice
        XCTAssertFalse(decoded.missingFilesSummary.includesOriginalMediaFiles)
        XCTAssertEqual(decoded.missingFilesSummary.totalAssetReferences, 2)
        XCTAssertEqual(decoded.missingFilesSummary.availableCount, 1)
        XCTAssertEqual(decoded.missingFilesSummary.missingCount, 1)
        XCTAssertEqual(decoded.missingFilesSummary.missingAssets.map(\.fileName), ["missing-shot.png"])
        XCTAssertTrue(decoded.mediaStorageNotice.contains("NOT included"))
        XCTAssertEqual(payload.missingFilesSummary.missingCount, 1)
    }

    func testMarkdownExportContainsOrderedScenesAndMissingNotice() throws {
        let project = try makeSampleProject(deleteSecondAsset: true)
        let outURL = temporaryDirectory.appending(path: "neon-harbor.md")

        try ExportService(context: context).exportProject(project, format: .markdown, to: outURL)
        let markdown = try String(contentsOf: outURL, encoding: .utf8)

        XCTAssertTrue(markdown.contains("# Neon Harbor"))
        XCTAssertTrue(markdown.contains("Original Media Included in Export:** No"))
        XCTAssertTrue(markdown.contains("### Scene 1: Close Up"))
        XCTAssertTrue(markdown.contains("### Scene 2: Arrival"))
        XCTAssertTrue(markdown.contains("MISSING:** `missing-shot.png`"))
        XCTAssertTrue(markdown.contains("Wide shot of Mira at Pier 9, volumetric rain"))
    }

    func testZIPExportCreatesValidArchiveWithExpectedEntries() throws {
        let project = try makeSampleProject(deleteSecondAsset: true)
        let outURL = temporaryDirectory.appending(path: "neon-harbor.zip")

        try ExportService(context: context).exportProject(project, format: .zip, to: outURL)

        let zipData = try Data(contentsOf: outURL)
        XCTAssertGreaterThan(zipData.count, 100)
        // ZIP local file header magic bytes: PK\x03\x04
        XCTAssertEqual(Array(zipData.prefix(4)), [0x50, 0x4B, 0x03, 0x04])

        // Verify the expected entry filenames exist inside the ZIP directory table
        XCTAssertNotNil(zipData.range(of: Data("project.json".utf8)))
        XCTAssertNotNil(zipData.range(of: Data("project.md".utf8)))
        XCTAssertNotNil(zipData.range(of: Data("asset-references-report.md".utf8)))
        // Verify original media file bytes/name are NOT silently bundled as an entry
        XCTAssertNil(zipData.range(of: Data("mira.png\0".utf8)))
    }

    func testImportJSONRoundTripPreservesRelationshipsOrderAndVersions() throws {
        let project = try makeSampleProject(deleteSecondAsset: false)
        let jsonURL = temporaryDirectory.appending(path: "roundtrip.json")
        try ExportService(context: context).exportProject(project, format: .json, to: jsonURL)

        let result = try ImportService(context: context).importProject(from: jsonURL)
        let imported = result.project

        XCTAssertNotEqual(imported.id, project.id)
        XCTAssertEqual(imported.name, "Neon Harbor (Imported)")
        XCTAssertEqual(imported.characters.map(\.name), ["Mira"])
        XCTAssertEqual(imported.locations.map(\.name), ["Pier 9"])
        XCTAssertEqual(SceneService.orderedScenes(in: imported).map(\.title), ["Close Up", "Arrival"])
        XCTAssertEqual(imported.assets.count, 2)
        XCTAssertEqual(result.missingAssetCount, 2, "Imported sandboxed assets start as missing until relinked")

        let arrival = try XCTUnwrap(SceneService.orderedScenes(in: imported).last)
        XCTAssertEqual(arrival.characters.map(\.name), ["Mira"])
        XCTAssertEqual(arrival.location?.name, "Pier 9")
        let imgPrompt = try XCTUnwrap(SceneService.prompt(of: .image, in: arrival))
        XCTAssertEqual(imgPrompt.versions.map(\.versionNumber), [1, 2])
    }

    func testImportJSONCreatedOnWindowsCamelCaseFormat() throws {
        let windowsJSON = """
        {
          "schemaVersion": 1,
          "exportedAt": "2026-12-08T00:00:00Z",
          "appVersion": "1.0.0 (Windows)",
          "mediaStorageNotice": "References only",
          "project": {
            "id": "11111111-1111-1111-1111-111111111111",
            "name": "From Windows",
            "summary": "Cross-platform test",
            "status": "inProgress",
            "createdAt": "2026-12-08T00:00:00Z",
            "modifiedAt": "2026-12-08T00:00:00Z",
            "coverImage": { "status": "none", "fileName": null, "lastKnownPath": null }
          },
          "characters": [],
          "locations": [],
          "scenes": [
            {
              "id": "22222222-2222-2222-2222-222222222222",
              "sceneNumber": 1,
              "orderIndex": 0,
              "title": "Opening Shot",
              "summary": "From Windows",
              "action": "",
              "durationSeconds": 5.0,
              "status": "ready",
              "createdAt": "2026-12-08T00:00:00Z",
              "modifiedAt": "2026-12-08T00:00:00Z",
              "characterIDs": [],
              "locationID": null,
              "promptIDs": [],
              "referenceAssetIDs": [],
              "generatedAssetIDs": []
            }
          ],
          "prompts": [],
          "assets": [
            {
              "id": "33333333-3333-3333-3333-333333333333",
              "fileName": "win-clip.mp4",
              "fileExtension": "mp4",
              "kind": "video",
              "fileSize": 2048,
              "lastKnownPath": "C:\\\\Videos\\\\win-clip.mp4",
              "isMissing": false,
              "availability": "available",
              "lastVerifiedAt": "2026-12-08T00:00:00Z",
              "createdAt": "2026-12-08T00:00:00Z",
              "referencedBySceneIDs": ["22222222-2222-2222-2222-222222222222"],
              "generatedForSceneIDs": [],
              "referencedByCharacterIDs": [],
              "referencedByLocationIDs": []
            }
          ],
          "missingFilesSummary": {
            "totalAssetReferences": 1,
            "availableCount": 1,
            "missingCount": 0,
            "coverImageMissing": false,
            "includesOriginalMediaFiles": false,
            "missingAssets": []
          }
        }
        """
        let data = try XCTUnwrap(windowsJSON.data(using: .utf8))
        let result = try ImportService(context: context).importProject(from: data)

        XCTAssertEqual(result.project.name, "From Windows")
        XCTAssertEqual(result.project.status, .inProgress)
        XCTAssertEqual(result.project.scenes.first?.status, .ready)
        XCTAssertEqual(result.project.assets.first?.lastKnownPath, "C:\\Videos\\win-clip.mp4")
        XCTAssertEqual(result.project.assets.first?.kind, .video)
    }
}
