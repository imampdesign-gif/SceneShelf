import XCTest
import SwiftData
@testable import SceneShelf

/// Verifies the SwiftData schema, relationships and delete rules.
final class ModelRelationshipTests: XCTestCase {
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

    private func insert(_ models: any PersistentModel...) {
        for model in models {
            context.insert(model)
        }
    }

    func testProjectRelationshipsAreConnected() throws {
        let project = Project(name: "Neon Harbor")
        context.insert(project)

        let character = StoryCharacter(name: "Mira", appearance: "Short silver hair")
        let location = StoryLocation(name: "Harbor at night")
        let scene = StoryScene(title: "Arrival", orderIndex: 0)
        let prompt = Prompt(title: "Arrival still", type: .image, text: "Wide shot of a neon harbor")
        let asset = Asset(fileName: "mira.png", fileExtension: "png", kind: .image)
        insert(character, location, scene, prompt, asset)

        project.characters.append(character)
        project.locations.append(location)
        project.scenes.append(scene)
        project.prompts.append(prompt)
        project.assets.append(asset)

        scene.characters.append(character)
        scene.location = location
        scene.prompts.append(prompt)
        scene.referenceAssets.append(asset)
        character.referenceAssets.append(asset)
        try context.save()

        XCTAssertEqual(character.project?.id, project.id)
        XCTAssertEqual(character.scenes.map(\.id), [scene.id])
        XCTAssertEqual(location.scenes.map(\.id), [scene.id])
        XCTAssertEqual(prompt.scene?.id, scene.id)
        XCTAssertEqual(asset.referencedByScenes.map(\.id), [scene.id])
        XCTAssertEqual(asset.referencedByCharacters.map(\.id), [character.id])
        XCTAssertTrue(asset.generatedForScenes.isEmpty)
    }

    func testCharacterIsSharedNotCopiedAcrossScenes() throws {
        let project = Project(name: "Shared")
        let character = StoryCharacter(name: "Kai", appearance: "Red jacket")
        let first = StoryScene(title: "One", orderIndex: 0)
        let second = StoryScene(title: "Two", orderIndex: 1)
        insert(project, character, first, second)
        project.characters.append(character)
        project.scenes.append(contentsOf: [first, second])
        first.characters.append(character)
        second.characters.append(character)
        try context.save()

        character.appearance = "Red jacket, scar over left eye"
        try context.save()

        XCTAssertEqual(first.characters.first?.appearance, "Red jacket, scar over left eye")
        XCTAssertEqual(second.characters.first?.appearance, "Red jacket, scar over left eye")
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryCharacter>()), 1)
    }

    func testDeletingProjectCascadesToOwnedRecords() throws {
        let project = Project(name: "Doomed")
        let character = StoryCharacter(name: "A")
        let location = StoryLocation(name: "B")
        let scene = StoryScene(title: "C", orderIndex: 0)
        let prompt = Prompt(title: "D", type: .video)
        let version = PromptVersion(versionNumber: 1, text: "v1")
        let asset = Asset(fileName: "e.mov", fileExtension: "mov", kind: .video)
        insert(project, character, location, scene, prompt, version, asset)
        project.characters.append(character)
        project.locations.append(location)
        project.scenes.append(scene)
        project.prompts.append(prompt)
        project.assets.append(asset)
        prompt.versions.append(version)
        scene.characters.append(character)
        try context.save()

        context.delete(project)
        try context.save()

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Project>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryCharacter>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryLocation>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryScene>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Prompt>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<PromptVersion>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Asset>()), 0)
    }

    func testDeletingProjectLeavesOtherProjectsIntact() throws {
        let doomed = Project(name: "Doomed")
        let kept = Project(name: "Kept")
        let keptScene = StoryScene(title: "Stays", orderIndex: 0)
        insert(doomed, kept, keptScene)
        kept.scenes.append(keptScene)
        try context.save()

        context.delete(doomed)
        try context.save()

        XCTAssertEqual(try context.fetch(FetchDescriptor<Project>()).map(\.name), ["Kept"])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryScene>()), 1)
    }

    func testDeletingCharacterUnlinksButKeepsScenes() throws {
        let project = Project(name: "P")
        let character = StoryCharacter(name: "Gone")
        let scene = StoryScene(title: "Kept", orderIndex: 0)
        insert(project, character, scene)
        project.characters.append(character)
        project.scenes.append(scene)
        scene.characters.append(character)
        try context.save()

        context.delete(character)
        try context.save()

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryScene>()), 1)
        XCTAssertTrue(scene.characters.isEmpty)
    }

    func testDeletingLocationClearsSceneLocation() throws {
        let location = StoryLocation(name: "Rooftop")
        let scene = StoryScene(title: "Chase", orderIndex: 0)
        insert(location, scene)
        scene.location = location
        try context.save()

        context.delete(location)
        try context.save()

        XCTAssertNil(scene.location)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryScene>()), 1)
    }

    func testDeletingSceneKeepsPromptsAndAssets() throws {
        let project = Project(name: "P")
        let scene = StoryScene(title: "S", orderIndex: 0)
        let prompt = Prompt(title: "Keep me", type: .negative)
        let asset = Asset(fileName: "x.wav", fileExtension: "wav", kind: .audio)
        insert(project, scene, prompt, asset)
        project.scenes.append(scene)
        project.prompts.append(prompt)
        project.assets.append(asset)
        scene.prompts.append(prompt)
        scene.generatedAssets.append(asset)
        try context.save()

        context.delete(scene)
        try context.save()

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Prompt>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Asset>()), 1)
        XCTAssertNil(prompt.scene)
        XCTAssertTrue(asset.generatedForScenes.isEmpty)
        XCTAssertEqual(prompt.project?.id, project.id)
    }

    func testDeletingPromptCascadesToVersions() throws {
        let prompt = Prompt(title: "P", type: .voiceover, text: "v2")
        let v1 = PromptVersion(versionNumber: 1, text: "v1")
        insert(prompt, v1)
        prompt.versions.append(v1)
        try context.save()

        context.delete(prompt)
        try context.save()

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<PromptVersion>()), 0)
    }
}
