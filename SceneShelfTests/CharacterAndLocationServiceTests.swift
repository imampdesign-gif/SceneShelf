import XCTest
import SwiftData
@testable import SceneShelf

final class CharacterAndLocationServiceTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        container = try AppModelContainer.makeInMemory()
        context = ModelContext(container)
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appending(path: "SceneShelfPhase3Tests-\(UUID().uuidString)", directoryHint: .isDirectory)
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

    func testCreateUpdateAndDeleteCharacterWithReferenceImages() throws {
        let project = try ProjectService(context: context).createProject(name: "Neon Harbor")
        let ref1 = try writeTinyPNG(named: "mira-front.png")
        let ref2 = try writeTinyPNG(named: "mira-side.png")

        let assetService = AssetService(context: context)
        let assets = try assetService.importImageReferences(urls: [ref1, ref2], into: project)
        XCTAssertEqual(assets.count, 2)
        XCTAssertEqual(project.assets.count, 2)

        let charService = CharacterService(context: context)
        let character = try charService.createCharacter(
            in: project,
            name: "  Mira Vance  ",
            appearance: " Silver bob hair ",
            clothing: " Dark trench coat ",
            notes: " Calm under pressure ",
            referenceAssets: assets
        )

        XCTAssertEqual(character.name, "Mira Vance")
        XCTAssertEqual(character.appearance, "Silver bob hair")
        XCTAssertEqual(character.clothing, "Dark trench coat")
        XCTAssertEqual(character.notes, "Calm under pressure")
        XCTAssertEqual(character.project?.id, project.id)
        XCTAssertEqual(character.referenceAssets.count, 2)

        try charService.updateCharacter(
            character,
            name: "Mira K. Vance",
            appearance: "Silver bob hair, amber eyes",
            clothing: "Dark trench coat",
            notes: "Updated notes"
        )
        XCTAssertEqual(character.name, "Mira K. Vance")
        XCTAssertEqual(character.appearance, "Silver bob hair, amber eyes")

        // Detaching a reference image leaves the project's asset and original file intact.
        try charService.detachReferenceAsset(assets[0], from: character)
        XCTAssertEqual(character.referenceAssets.count, 1)
        XCTAssertEqual(project.assets.count, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: ref1.path(percentEncoded: false)))

        // Deleting a character unlinks scenes without deleting scenes or assets.
        let scene = StoryScene(title: "Opening", orderIndex: 0)
        context.insert(scene)
        project.scenes.append(scene)
        scene.characters.append(character)
        try context.save()

        try charService.deleteCharacter(character)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryCharacter>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryScene>()), 1)
        XCTAssertTrue(scene.characters.isEmpty)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Asset>()), 2)
    }

    func testCharacterRejectsBlankName() throws {
        let project = try ProjectService(context: context).createProject(name: "P")
        XCTAssertThrowsError(
            try CharacterService(context: context).createCharacter(in: project, name: "  \n ")
        ) { error in
            XCTAssertEqual(error as? CharacterValidationError, .emptyName)
        }
    }

    func testCreateUpdateAndDeleteLocationAndRelinkAsset() throws {
        let project = try ProjectService(context: context).createProject(name: "City")
        let img1 = try writeTinyPNG(named: "alley-old.png")
        let img2 = try writeTinyPNG(named: "alley-new.png")

        let assetService = AssetService(context: context)
        let imported = try assetService.importImageReferences(urls: [img1], into: project)
        let asset = try XCTUnwrap(imported.first)

        // Importing the same path again reuses the project's existing Asset record.
        let reimported = try assetService.importImageReferences(urls: [img1], into: project)
        XCTAssertEqual(reimported.map(\.id), [asset.id])
        XCTAssertEqual(project.assets.count, 1)

        let locService = LocationService(context: context)
        let location = try locService.createLocation(
            in: project,
            name: "  Rainy Alley ",
            summary: "Narrow cyber alley",
            environment: "Wet asphalt, neon signs",
            lighting: "Cyan & magenta reflections",
            referenceAssets: imported
        )
        XCTAssertEqual(location.name, "Rainy Alley")
        XCTAssertEqual(location.referenceAssets.count, 1)

        try locService.updateLocation(
            location,
            name: "Neon Alley",
            summary: "Narrow cyber alley",
            environment: "Wet asphalt, steam vents",
            lighting: "Amber streetlights"
        )
        XCTAssertEqual(location.name, "Neon Alley")
        XCTAssertEqual(location.lighting, "Amber streetlights")

        // Simulate missing & relink to a new file.
        try assetService.setMissing(asset, isMissing: true)
        XCTAssertTrue(asset.isMissing)

        try assetService.relinkAsset(asset, to: img2)
        XCTAssertFalse(asset.isMissing)
        XCTAssertEqual(asset.fileName, "alley-new.png")

        try locService.deleteLocation(location)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryLocation>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Asset>()), 1)
    }

    func testLocationRejectsBlankName() throws {
        let project = try ProjectService(context: context).createProject(name: "P")
        XCTAssertThrowsError(
            try LocationService(context: context).createLocation(in: project, name: " ")
        ) { error in
            XCTAssertEqual(error as? LocationValidationError, .emptyName)
        }
    }
}
