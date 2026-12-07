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
}
