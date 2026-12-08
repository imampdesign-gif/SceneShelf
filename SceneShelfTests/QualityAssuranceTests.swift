import XCTest
import SwiftData
@testable import SceneShelf

/// End-to-end Phase 8 QA suite covering persistence across restart, relationships,
/// cross-project validation, project deletion, missing files, file permissions and exports.
final class QualityAssuranceTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appending(path: "SceneShelfQATests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
    }

    private func writeTinyPNG(named fileName: String) throws -> URL {
        let base64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
        let data = try XCTUnwrap(Data(base64Encoded: base64))
        let url = temporaryDirectory.appending(path: fileName, directoryHint: .notDirectory)
        try data.write(to: url)
        return url
    }

    func testFullProductionGraphPersistsAcrossAppRestart() throws {
        let storeURL = temporaryDirectory.appending(path: "FullRestart.store")
        let refImageURL = try writeTinyPNG(named: "mira-ref.png")
        let genVideoURL = temporaryDirectory.appending(path: "shot1.mp4")
        try Data([0x00, 0x00, 0x01]).write(to: genVideoURL)

        var savedProjectID: UUID!

        do {
            let container = try AppModelContainer.make(storeURL: storeURL)
            let context = ModelContext(container)
            let project = try ProjectService(context: context).createProject(
                name: "Skyline Chronicles",
                summary: "Sci-fi anthology",
                status: .inProgress
            )
            savedProjectID = project.id

            let assets = try AssetService(context: context).importMediaReferences(
                urls: [refImageURL, genVideoURL],
                into: project
            )
            let mira = try CharacterService(context: context).createCharacter(
                in: project,
                name: "Mira",
                appearance: "Silver hair",
                clothing: "Flight jacket",
                referenceAssets: [assets[0]]
            )
            let roof = try LocationService(context: context).createLocation(
                in: project,
                name: "Rooftop",
                lighting: "Blue hour",
                referenceAssets: [assets[0]]
            )

            let sceneService = SceneService(context: context)
            let s1 = try sceneService.createScene(
                in: project,
                title: "Takeoff",
                durationSeconds: 7,
                status: .approved,
                characters: [mira],
                location: roof,
                promptTexts: [.video: "Slow crane up over rooftop"],
                referenceAssets: [assets[0]],
                generatedAssets: [assets[1]]
            )
            let s2 = try sceneService.createScene(in: project, title: "Intro")
            try sceneService.moveScene(s2, by: -1)
            _ = s1
        }

        // Simulate full restart by opening a brand-new ModelContainer
        let restarted = try AppModelContainer.make(storeURL: storeURL)
        let context = ModelContext(restarted)
        let projects = try context.fetch(FetchDescriptor<Project>())
        XCTAssertEqual(projects.count, 1)

        let project = try XCTUnwrap(projects.first)
        XCTAssertEqual(project.id, savedProjectID)
        XCTAssertEqual(project.status, .inProgress)
        XCTAssertEqual(project.characters.map(\.name), ["Mira"])
        XCTAssertEqual(project.locations.map(\.name), ["Rooftop"])
        XCTAssertEqual(SceneService.orderedScenes(in: project).map(\.title), ["Intro", "Takeoff"])

        let takeoff = try XCTUnwrap(SceneService.orderedScenes(in: project).last)
        XCTAssertEqual(takeoff.sceneNumber, 2)
        XCTAssertEqual(takeoff.characters.map(\.name), ["Mira"])
        XCTAssertEqual(takeoff.location?.name, "Rooftop")
        XCTAssertEqual(SceneService.prompt(of: .video, in: takeoff)?.text, "Slow crane up over rooftop")
        XCTAssertEqual(takeoff.referenceAssets.map(\.fileName), ["mira-ref.png"])
        XCTAssertEqual(takeoff.generatedAssets.map(\.fileName), ["shot1.mp4"])

        // Export directly from reopened store
        let exportURL = temporaryDirectory.appending(path: "reopened.zip")
        let payload = try ExportService(context: context).exportProject(project, format: .zip, to: exportURL)
        XCTAssertEqual(payload.missingFilesSummary.missingCount, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: exportURL.path(percentEncoded: false)))
    }

    func testCrossProjectAssetAttachmentIsRejected() throws {
        let container = try AppModelContainer.makeInMemory()
        let context = ModelContext(container)

        let projectA = try ProjectService(context: context).createProject(name: "Project A")
        let projectB = try ProjectService(context: context).createProject(name: "Project B")

        let imgB = try writeTinyPNG(named: "b.png")
        let assetB = try XCTUnwrap(try AssetService(context: context).importImageReferences(urls: [imgB], into: projectB).first)

        let charA = try CharacterService(context: context).createCharacter(in: projectA, name: "Hero A")
        let locA = try LocationService(context: context).createLocation(in: projectA, name: "Loc A")
        let sceneA = try SceneService(context: context).createScene(in: projectA, title: "Scene A")

        try CharacterService(context: context).attachReferenceAssets([assetB], to: charA)
        try LocationService(context: context).attachReferenceAssets([assetB], to: locA)
        try SceneService(context: context).attachAssets([assetB], to: sceneA, role: .reference)

        XCTAssertTrue(charA.referenceAssets.isEmpty)
        XCTAssertTrue(locA.referenceAssets.isEmpty)
        XCTAssertTrue(sceneA.referenceAssets.isEmpty)
    }

    func testDeletingProjectClearsNavigationAndPreservesFilesOnDisk() throws {
        let container = try AppModelContainer.makeInMemory()
        let context = ModelContext(container)

        let project = try ProjectService(context: context).createProject(name: "Temp Project")
        let img = try writeTinyPNG(named: "do-not-delete.png")
        let asset = try XCTUnwrap(try AssetService(context: context).importImageReferences(urls: [img], into: project).first)
        let character = try CharacterService(context: context).createCharacter(in: project, name: "Char", referenceAssets: [asset])
        let location = try LocationService(context: context).createLocation(in: project, name: "Loc", referenceAssets: [asset])
        let scene = try SceneService(context: context).createScene(in: project, title: "Scene")
        let prompt = try PromptService(context: context).createPrompt(in: project, scene: scene, title: "P", type: .image, text: "hi")

        let navigation = AppNavigation()
        navigation.selectedProjectID = project.id
        navigation.selectedCharacterID = character.id
        navigation.selectedLocationID = location.id
        navigation.selectedSceneID = scene.id
        navigation.selectedPromptID = prompt.id
        navigation.selectedAssetID = asset.id

        navigation.clearSelections(forDeletedProject: project)
        try ProjectService(context: context).deleteProject(project)

        XCTAssertNil(navigation.selectedProjectID)
        XCTAssertNil(navigation.selectedCharacterID)
        XCTAssertNil(navigation.selectedLocationID)
        XCTAssertNil(navigation.selectedSceneID)
        XCTAssertNil(navigation.selectedPromptID)
        XCTAssertNil(navigation.selectedAssetID)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Project>()), 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: img.path(percentEncoded: false)))
    }

    @MainActor
    func testFilePermissionAndThumbnailDiskCacheRoundTrip() async throws {
        let container = try AppModelContainer.makeInMemory()
        let context = ModelContext(container)

        let project = try ProjectService(context: context).createProject(name: "Perms")
        let img = try writeTinyPNG(named: "readable.png")
        let asset = try XCTUnwrap(try AssetService(context: context).importImageReferences(urls: [img], into: project).first)

        // Verify security-scoped access reads bytes cleanly
        let bookmark = try XCTUnwrap(asset.bookmarkData)
        guard case .resolved(let resolvedURL, _) = SecurityBookmarkService.resolveBookmark(bookmark) else {
            return XCTFail("Expected bookmark to resolve")
        }
        let byteCount = try SecurityBookmarkService.withSecurityScopedAccess(to: resolvedURL) { url in
            try Data(contentsOf: url).count
        }
        XCTAssertGreaterThan(byteCount, 0)

        // Verify thumbnail disk cache persists and clears cleanly without touching original file
        ThumbnailService.shared.clearCache()
        _ = await ThumbnailService.shared.thumbnail(for: asset, maxPixelSize: 256)
        XCTAssertGreaterThan(ThumbnailService.shared.diskCacheSizeBytes(), 0)

        ThumbnailService.shared.clearCache()
        XCTAssertEqual(ThumbnailService.shared.diskCacheSizeBytes(), 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: img.path(percentEncoded: false)))
    }
}
