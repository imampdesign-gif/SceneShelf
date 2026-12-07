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

    func testUpdateProjectTrimsUpdatesFieldsAndTouchesModifiedDate() throws {
        let service = ProjectService(context: context)
        let project = try service.createProject(name: "Initial", summary: "Old", status: .planning)
        let earlier = Date(timeIntervalSince1970: 1_000_000)
        project.modifiedAt = earlier
        let sampleBookmark = Data([0x01, 0x02, 0x03])

        try service.updateProject(
            project,
            name: "  Updated Title  ",
            summary: "\n New logline \n",
            status: .inProgress,
            coverBookmarkData: sampleBookmark
        )

        XCTAssertEqual(project.name, "Updated Title")
        XCTAssertEqual(project.summary, "New logline")
        XCTAssertEqual(project.status, .inProgress)
        XCTAssertEqual(project.coverBookmarkData, sampleBookmark)
        XCTAssertGreaterThan(project.modifiedAt, earlier)
    }

    func testUpdateProjectRejectsBlankNameWithoutModifyingProject() throws {
        let service = ProjectService(context: context)
        let project = try service.createProject(name: "Keep Me", summary: "Summary", status: .planning)

        XCTAssertThrowsError(
            try service.updateProject(project, name: "   ", summary: "Changed", status: .archived, coverBookmarkData: nil)
        ) { error in
            XCTAssertEqual(error as? ProjectValidationError, .emptyName)
        }

        XCTAssertEqual(project.name, "Keep Me")
        XCTAssertEqual(project.summary, "Summary")
        XCTAssertEqual(project.status, .planning)
    }

    func testUpdateStatusAndCoverBookmark() throws {
        let service = ProjectService(context: context)
        let project = try service.createProject(name: "Clip")
        let initialModified = Date(timeIntervalSince1970: 500_000)
        project.modifiedAt = initialModified

        try service.updateStatus(project, to: .planning)
        XCTAssertEqual(project.modifiedAt, initialModified, "No-op status update should not bump modifiedAt")

        try service.updateStatus(project, to: .completed)
        XCTAssertEqual(project.status, .completed)
        XCTAssertGreaterThan(project.modifiedAt, initialModified)

        let bookmark = Data([0xAA, 0xBB])
        try service.setCoverBookmark(project, data: bookmark)
        XCTAssertEqual(project.coverBookmarkData, bookmark)

        try service.setCoverBookmark(project, data: nil)
        XCTAssertNil(project.coverBookmarkData)
    }

    func testDeleteProjectRemovesFromStore() throws {
        let service = ProjectService(context: context)
        let doomed = try service.createProject(name: "Doomed")
        let kept = try service.createProject(name: "Kept")
        let scene = StoryScene(title: "Shot 1", orderIndex: 0)
        context.insert(scene)
        doomed.scenes.append(scene)
        try context.save()

        try service.deleteProject(doomed)

        let remaining = try context.fetch(FetchDescriptor<Project>())
        XCTAssertEqual(remaining.map(\.id), [kept.id])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryScene>()), 0)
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
