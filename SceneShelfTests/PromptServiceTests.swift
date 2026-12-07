import XCTest
import SwiftData
@testable import SceneShelf

final class PromptServiceTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUpWithError() throws {
        container = try AppModelContainer.makeInMemory()
        context = ModelContext(container)
    }

    override func tearDownWithError() throws {
        context = nil
        container = nil
    }

    func testCreateSaveVersionHistoryAndRestorePrompt() throws {
        let project = try ProjectService(context: context).createProject(name: "Neon")
        let scene = try SceneService(context: context).createScene(in: project, title: "Intro")
        let service = PromptService(context: context)

        let v1Text = "  Wide cyber harbor, rain reflections  "
        let prompt = try service.createPrompt(
            in: project,
            scene: scene,
            title: "  Establishing Still ",
            type: .image,
            text: v1Text
        )

        XCTAssertEqual(prompt.title, "Establishing Still")
        XCTAssertEqual(prompt.text, v1Text, "Prompt text must remain verbatim")
        XCTAssertEqual(prompt.project?.id, project.id)
        XCTAssertEqual(prompt.scene?.id, scene.id)
        XCTAssertEqual(prompt.versions.map(\.versionNumber), [1])

        let v2Text = "Close-up harbor neon reflections, 35mm"
        try service.savePrompt(prompt, title: "Establishing Still", type: .video, scene: nil, text: v2Text)

        XCTAssertEqual(prompt.type, .video)
        XCTAssertNil(prompt.scene)
        XCTAssertEqual(prompt.text, v2Text)
        XCTAssertEqual(PromptService.orderedVersions(of: prompt).map(\.versionNumber), [2, 1])

        // Restore v1 -> text matches v1 and v3 snapshot is recorded so v2 stays in history
        let v1 = try XCTUnwrap(prompt.versions.first(where: { $0.versionNumber == 1 }))
        try service.restoreVersion(v1, on: prompt)

        XCTAssertEqual(prompt.text, v1Text)
        XCTAssertEqual(PromptService.orderedVersions(of: prompt).map(\.versionNumber), [3, 2, 1])

        // Restoring already-current text is a no-op
        try service.restoreVersion(v1, on: prompt)
        XCTAssertEqual(prompt.versions.count, 3)
    }

    func testPromptRejectsBlankTitle() throws {
        let project = try ProjectService(context: context).createProject(name: "P")
        let service = PromptService(context: context)

        XCTAssertThrowsError(try service.createPrompt(in: project, title: "   ", type: .negative, text: "blur")) { error in
            XCTAssertEqual(error as? PromptValidationError, .emptyTitle)
        }
    }

    func testDeletePromptCascadesVersionsAndPreservesScene() throws {
        let project = try ProjectService(context: context).createProject(name: "P")
        let scene = try SceneService(context: context).createScene(in: project, title: "S")
        let service = PromptService(context: context)
        let prompt = try service.createPrompt(in: project, scene: scene, title: "VO", type: .voiceover, text: "Line 1")
        try service.savePrompt(prompt, title: "VO", type: .voiceover, scene: scene, text: "Line 2")

        try service.deletePrompt(prompt)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Prompt>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<PromptVersion>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryScene>()), 1)
        XCTAssertTrue(scene.prompts.isEmpty)
    }
}
