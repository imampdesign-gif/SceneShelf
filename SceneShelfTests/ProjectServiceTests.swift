import XCTest
import SwiftData
@testable import SceneShelf

final class ProjectServiceTests: XCTestCase {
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

    func testCreateProjectTrimsAndSaves() throws {
        let project = try ProjectService(context: context)
            .createProject(name: "  Neon Harbor  ", summary: "\n A short film ", status: .inProgress)

        XCTAssertEqual(project.name, "Neon Harbor")
        XCTAssertEqual(project.summary, "A short film")
        XCTAssertEqual(project.status, .inProgress)

        let stored = try context.fetch(FetchDescriptor<Project>())
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored.first?.id, project.id)
    }

    func testCreateProjectRejectsBlankName() {
        XCTAssertThrowsError(try ProjectService(context: context).createProject(name: "   ")) { error in
            XCTAssertEqual(error as? ProjectValidationError, .emptyName)
        }
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Project>()), 0)
    }

    func testUnknownStatusFallsBackToPlanning() {
        let project = Project(name: "Legacy")
        project.statusRaw = "somethingElse"
        XCTAssertEqual(project.status, .planning)
    }
}

final class PersistenceTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appending(path: "SceneShelfTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
    }

    /// Simulates a relaunch: data written by one container is read by a fresh one.
    func testDataSurvivesReopeningTheStore() throws {
        let storeURL = temporaryDirectory.appending(path: "Library.store")

        do {
            let container = try AppModelContainer.make(storeURL: storeURL)
            let context = ModelContext(container)
            let project = try ProjectService(context: context).createProject(name: "Persistent")
            let scene = StoryScene(title: "Opening", orderIndex: 0)
            context.insert(scene)
            project.scenes.append(scene)
            try context.save()
        }

        let reopened = try AppModelContainer.make(storeURL: storeURL)
        let context = ModelContext(reopened)
        let projects = try context.fetch(FetchDescriptor<Project>())
        XCTAssertEqual(projects.map(\.name), ["Persistent"])
        XCTAssertEqual(projects.first?.scenes.map(\.title), ["Opening"])
    }
}
