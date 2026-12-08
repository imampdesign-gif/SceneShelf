import XCTest
@testable import SceneShelf

final class ViewModelTests: XCTestCase {
    private func makeProject(_ name: String, summary: String = "", status: ProjectStatus = .planning,
                             modifiedOffset: TimeInterval = 0, createdOffset: TimeInterval = 0) -> Project {
        let project = Project(name: name, summary: summary, status: status)
        project.modifiedAt = Date(timeIntervalSince1970: 1_000_000 + modifiedOffset)
        project.createdAt = Date(timeIntervalSince1970: 1_000_000 + createdOffset)
        return project
    }

    func testFilterSearchesNameAndSummaryCaseInsensitively() {
        let projects = [
            makeProject("Neon Harbor"),
            makeProject("Desert Run", summary: "A HARBOR flashback"),
            makeProject("Moonlight")
        ]
        let result = ProjectListFilter(searchText: " harbor ").apply(to: projects)
        XCTAssertEqual(Set(result.map(\.name)), ["Neon Harbor", "Desert Run"])
    }

    func testFilterByStatus() {
        let projects = [
            makeProject("A", status: .completed),
            makeProject("B", status: .planning)
        ]
        let result = ProjectListFilter(status: .completed).apply(to: projects)
        XCTAssertEqual(result.map(\.name), ["A"])
    }

    func testSortOrders() {
        let projects = [
            makeProject("beta", modifiedOffset: 10, createdOffset: 300),
            makeProject("Alpha", modifiedOffset: 30, createdOffset: 100),
            makeProject("gamma", modifiedOffset: 20, createdOffset: 200)
        ]
        XCTAssertEqual(ProjectListFilter(sortOrder: .lastModified).apply(to: projects).map(\.name), ["Alpha", "gamma", "beta"])
        XCTAssertEqual(ProjectListFilter(sortOrder: .created).apply(to: projects).map(\.name), ["beta", "gamma", "Alpha"])
        XCTAssertEqual(ProjectListFilter(sortOrder: .name).apply(to: projects).map(\.name), ["Alpha", "beta", "gamma"])
    }

    func testMonogram() {
        XCTAssertEqual(Project(name: "neon harbor episode").monogram, "NH")
        XCTAssertEqual(Project(name: "Solo").monogram, "S")
        XCTAssertEqual(Project(name: "   ").monogram, "?")
    }

    func testGreetingByHour() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        func date(hour: Int) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: hour)))
        }
        XCTAssertEqual(Greeting.text(for: try date(hour: 8), calendar: calendar), "Good morning")
        XCTAssertEqual(Greeting.text(for: try date(hour: 13), calendar: calendar), "Good afternoon")
        XCTAssertEqual(Greeting.text(for: try date(hour: 19), calendar: calendar), "Good evening")
        XCTAssertEqual(Greeting.text(for: try date(hour: 2), calendar: calendar), "Welcome back")
    }

    func testEmptyLibrarySummary() {
        XCTAssertEqual(LibrarySummary(projects: []), LibrarySummary())
    }

    func testAppNavigationOpenProject() {
        let navigation = AppNavigation()
        let project = Project(name: "Episode 1")

        navigation.openProject(project)

        XCTAssertEqual(navigation.selection, .projects)
        XCTAssertEqual(navigation.selectedProjectID, project.id)
    }

    func testCharacterAndLocationFilters() {
        let p1 = Project(name: "One")
        let p2 = Project(name: "Two")

        let c1 = StoryCharacter(name: "Zara", appearance: "Red coat")
        c1.project = p1
        let c2 = StoryCharacter(name: "Aria", notes: "Speaks softly, red scarf")
        c2.project = p2

        let charMatches = CharacterListFilter(searchText: "red", projectID: nil, sortOrder: .name)
            .apply(to: [c1, c2])
        XCTAssertEqual(charMatches.map(\.name), ["Aria", "Zara"])

        let charInP1 = CharacterListFilter(searchText: "", projectID: p1.id, sortOrder: .name)
            .apply(to: [c1, c2])
        XCTAssertEqual(charInP1.map(\.name), ["Zara"])

        let l1 = StoryLocation(name: "Harbor", lighting: "Foggy dawn")
        l1.project = p1
        let l2 = StoryLocation(name: "Atelier", environment: "Wooden loft")
        l2.project = p2

        let locMatches = LocationListFilter(searchText: "foggy", projectID: nil, sortOrder: .name)
            .apply(to: [l1, l2])
        XCTAssertEqual(locMatches.map(\.name), ["Harbor"])
    }

    func testSceneFilterAndDurationFormatter() {
        let project = Project(name: "Film")
        let loc = StoryLocation(name: "Skyline")
        let hero = StoryCharacter(name: "Nova")

        let s1 = StoryScene(title: "Intro", orderIndex: 1, status: .ready)
        s1.project = project
        s1.location = loc
        let s0 = StoryScene(title: "Prologue", orderIndex: 0, status: .draft)
        s0.project = project
        s0.characters = [hero]

        let ordered = SceneListFilter().apply(to: [s1, s0])
        XCTAssertEqual(ordered.map(\.title), ["Prologue", "Intro"])

        let filteredByChar = SceneListFilter(searchText: "nova").apply(to: [s1, s0])
        XCTAssertEqual(filteredByChar.map(\.title), ["Prologue"])

        let filteredByStatus = SceneListFilter(status: .ready).apply(to: [s1, s0])
        XCTAssertEqual(filteredByStatus.map(\.title), ["Intro"])

        XCTAssertEqual(SceneDurationFormatter.format(0), "—")
        XCTAssertEqual(SceneDurationFormatter.format(5), "5s")
        XCTAssertEqual(SceneDurationFormatter.format(4.5), "4.5s")
        XCTAssertEqual(SceneDurationFormatter.format(75), "1m 15s")
    }

    func testPromptFilterAndStats() {
        let project = Project(name: "Harbor")
        let scene = StoryScene(title: "Opening", orderIndex: 0)
        let p1 = Prompt(title: "Alpha", type: .image, text: "Neon rain")
        p1.project = project
        p1.scene = scene
        p1.modifiedAt = Date(timeIntervalSince1970: 100)

        let p2 = Prompt(title: "Beta", type: .negative, text: "blurry, distorted")
        p2.project = project
        p2.modifiedAt = Date(timeIntervalSince1970: 200)

        let byType = PromptListFilter(type: .negative).apply(to: [p1, p2])
        XCTAssertEqual(byType.map(\.title), ["Beta"])

        let bySceneName = PromptListFilter(searchText: "opening").apply(to: [p1, p2])
        XCTAssertEqual(bySceneName.map(\.title), ["Alpha"])

        XCTAssertEqual(PromptStats.characterCount(for: "hello world"), 11)
        XCTAssertEqual(PromptStats.wordCount(for: "hello   world\nagain"), 3)
    }

    func testAssetFilterAndSorting() {
        let project = Project(name: "Harbor")
        let a1 = Asset(fileName: "hero.png", fileExtension: "png", kind: .image, fileSize: 1000, lastKnownPath: "/tmp/hero.png")
        a1.project = project
        let a2 = Asset(fileName: "clip.mp4", fileExtension: "mp4", kind: .video, fileSize: 5000, lastKnownPath: "/tmp/clip.mp4")
        a2.project = project
        a2.isMissing = true

        let onlyMissing = AssetListFilter(availability: .missing).apply(to: [a1, a2])
        XCTAssertEqual(onlyMissing.map(\.fileName), ["clip.mp4"])

        let onlyImages = AssetListFilter(kind: .image).apply(to: [a1, a2])
        XCTAssertEqual(onlyImages.map(\.fileName), ["hero.png"])

        let bySize = AssetListFilter(sortOrder: .size).apply(to: [a1, a2])
        XCTAssertEqual(bySize.map(\.fileName), ["clip.mp4", "hero.png"])
    }
}
