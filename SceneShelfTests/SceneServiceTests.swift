import XCTest
import SwiftData
@testable import SceneShelf

final class SceneServiceTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        container = try AppModelContainer.makeInMemory()
        context = ModelContext(container)
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appending(path: "SceneShelfPhase4Tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
        context = nil
        container = nil
    }

    private func writeMediaFile(named fileName: String, content: Data = Data([0x01, 0x02])) throws -> URL {
        let url = temporaryDirectory.appending(path: fileName, directoryHint: .notDirectory)
        try content.write(to: url)
        return url
    }

    func testCreateSceneLinksCastLocationPromptsAndAssets() throws {
        let project = try ProjectService(context: context).createProject(name: "Harbor")
        let mira = try CharacterService(context: context).createCharacter(
            in: project,
            name: "Mira",
            appearance: "Silver hair"
        )
        let kai = try CharacterService(context: context).createCharacter(
            in: project,
            name: "Kai",
            appearance: "Red jacket"
        )
        let dock = try LocationService(context: context).createLocation(in: project, name: "Pier 9")

        let refURL = try writeMediaFile(named: "storyboard.png")
        let genURL = try writeMediaFile(named: "take1.mp4")
        let assetService = AssetService(context: context)
        let refAssets = try assetService.importMediaReferences(urls: [refURL], into: project)
        let genAssets = try assetService.importMediaReferences(urls: [genURL], into: project)

        XCTAssertEqual(refAssets.first?.kind, .image)
        XCTAssertEqual(genAssets.first?.kind, .video)

        let sceneService = SceneService(context: context)
        let rawPrompt = "  keep leading spaces  "
        let scene = try sceneService.createScene(
            in: project,
            title: "  Arrival  ",
            summary: "Wide harbor reveal",
            action: "Slow push-in",
            durationSeconds: 6.5,
            status: .ready,
            characters: [mira, kai],
            location: dock,
            promptTexts: [
                .image: rawPrompt,
                .video: "Camera glides forward",
                .negative: "blur, watermark",
                .voiceover: "We arrived before dawn."
            ],
            referenceAssets: refAssets,
            generatedAssets: genAssets
        )

        XCTAssertEqual(scene.title, "Arrival")
        XCTAssertEqual(scene.sceneNumber, 1)
        XCTAssertEqual(scene.durationSeconds, 6.5)
        XCTAssertEqual(scene.status, .ready)
        XCTAssertEqual(Set(scene.characters.map(\.name)), ["Mira", "Kai"])
        XCTAssertEqual(scene.location?.id, dock.id)
        XCTAssertEqual(SceneService.prompt(of: .image, in: scene)?.text, rawPrompt, "Prompt text must not be modified")
        XCTAssertEqual(SceneService.prompt(of: .video, in: scene)?.versions.count, 1)
        XCTAssertEqual(scene.referenceAssets.count, 1)
        XCTAssertEqual(scene.generatedAssets.count, 1)

        // Character consistency: descriptions remain untouched across scenes.
        XCTAssertEqual(mira.appearance, "Silver hair")
        XCTAssertEqual(kai.appearance, "Red jacket")
    }

    func testSceneReorderingDuplicateAndDeleteRenumbering() throws {
        let project = try ProjectService(context: context).createProject(name: "Order")
        let service = SceneService(context: context)

        let s1 = try service.createScene(in: project, title: "One")
        let s2 = try service.createScene(in: project, title: "Two")
        let s3 = try service.createScene(in: project, title: "Three")

        XCTAssertEqual(SceneService.orderedScenes(in: project).map(\.sceneNumber), [1, 2, 3])

        // Move scene 3 earlier by 1 -> [One, Three, Two]
        try service.moveScene(s3, by: -1)
        XCTAssertEqual(SceneService.orderedScenes(in: project).map(\.title), ["One", "Three", "Two"])
        XCTAssertEqual(s3.sceneNumber, 2)
        XCTAssertEqual(s2.sceneNumber, 3)

        // Drag reorder scene 2 ("Two", index 2) before scene 1 ("One", index 0) -> [Two, One, Three]
        try service.reorderScene(id: s2.id, beforeOrAt: s1)
        XCTAssertEqual(SceneService.orderedScenes(in: project).map(\.title), ["Two", "One", "Three"])

        // Duplicate "One" (at index 1) -> inserted at index 2
        let copy = try service.duplicateScene(s1)
        XCTAssertEqual(copy.title, "One Copy")
        XCTAssertEqual(copy.status, .draft)
        XCTAssertEqual(SceneService.orderedScenes(in: project).map(\.title), ["Two", "One", "One Copy", "Three"])

        // Delete "One" -> remaining renumbered 1, 2, 3
        try service.deleteScene(s1)
        let orderedAfterDelete = SceneService.orderedScenes(in: project)
        XCTAssertEqual(orderedAfterDelete.map(\.title), ["Two", "One Copy", "Three"])
        XCTAssertEqual(orderedAfterDelete.map(\.sceneNumber), [1, 2, 3])
    }

    func testUpdatingScenePromptsAppendsVersionHistoryWithoutModifyingText() throws {
        let project = try ProjectService(context: context).createProject(name: "Prompts")
        let service = SceneService(context: context)
        let scene = try service.createScene(
            in: project,
            title: "Shot",
            promptTexts: [.image: "v1 prompt"]
        )

        try service.updateScene(
            scene,
            title: "Shot",
            summary: "",
            action: "",
            durationSeconds: 4,
            status: .generated,
            characters: [],
            location: nil,
            promptTexts: [.image: "v2 prompt  "]
        )

        let prompt = try XCTUnwrap(SceneService.prompt(of: .image, in: scene))
        XCTAssertEqual(prompt.text, "v2 prompt  ")
        XCTAssertEqual(prompt.versions.map(\.versionNumber).sorted(), [1, 2])
    }

    func testSceneValidationRejectsEmptyTitleAndNegativeDuration() throws {
        let project = try ProjectService(context: context).createProject(name: "P")
        let service = SceneService(context: context)

        XCTAssertThrowsError(try service.createScene(in: project, title: "   ")) { error in
            XCTAssertEqual(error as? SceneValidationError, .emptyTitle)
        }
        XCTAssertThrowsError(try service.createScene(in: project, title: "Valid", durationSeconds: -1)) { error in
            XCTAssertEqual(error as? SceneValidationError, .negativeDuration)
        }
    }

    func testSceneOrderPersistsAcrossReopen() throws {
        let storeURL = temporaryDirectory.appending(path: "SceneOrder.store")

        do {
            let persistent = try AppModelContainer.make(storeURL: storeURL)
            let ctx = ModelContext(persistent)
            let project = try ProjectService(context: ctx).createProject(name: "Film")
            let service = SceneService(context: ctx)
            let a = try service.createScene(in: project, title: "First")
            let b = try service.createScene(in: project, title: "Second")
            try service.moveScene(b, by: -1)
            _ = a
        }

        let reopened = try AppModelContainer.make(storeURL: storeURL)
        let ctx = ModelContext(reopened)
        let projects = try ctx.fetch(FetchDescriptor<Project>())
        let project = try XCTUnwrap(projects.first)
        XCTAssertEqual(SceneService.orderedScenes(in: project).map(\.title), ["Second", "First"])
    }
}
