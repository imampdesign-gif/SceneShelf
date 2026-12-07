import XCTest
import AppKit
@testable import SceneShelf

final class SecurityBookmarkServiceTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appending(path: "SceneShelfBookmarkTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
    }

    private func writeTinyPNG(named fileName: String) throws -> URL {
        // Valid 1x1 transparent PNG
        let base64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
        let data = try XCTUnwrap(Data(base64Encoded: base64))
        let url = temporaryDirectory.appending(path: fileName, directoryHint: .notDirectory)
        try data.write(to: url)
        return url
    }

    func testCreateAndResolveBookmarkForExistingImageFile() throws {
        let imageURL = try writeTinyPNG(named: "cover.png")
        let bookmark = try SecurityBookmarkService.createReadOnlyBookmark(for: imageURL)

        let info = SecurityBookmarkService.metadata(fromBookmarkData: bookmark)
        XCTAssertEqual(info.name, "cover.png")

        switch SecurityBookmarkService.resolveBookmark(bookmark) {
        case .resolved(let resolvedURL, _):
            let exists = SecurityBookmarkService.withSecurityScopedAccess(to: resolvedURL) { url in
                FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
            }
            XCTAssertTrue(exists)
            XCTAssertEqual(resolvedURL.lastPathComponent, "cover.png")
        case .missing, .failed:
            XCTFail("Expected bookmark to resolve for an existing file")
        }
    }

    func testResolveBookmarkReportsMissingAfterFileIsDeleted() throws {
        let imageURL = try writeTinyPNG(named: "deleted-cover.png")
        let bookmark = try SecurityBookmarkService.createReadOnlyBookmark(for: imageURL)
        try FileManager.default.removeItem(at: imageURL)

        switch SecurityBookmarkService.resolveBookmark(bookmark) {
        case .missing(let lastKnownName, _):
            XCTAssertEqual(lastKnownName, "deleted-cover.png")
        case .resolved, .failed:
            XCTFail("Expected deleted file to resolve as missing")
        }
    }

    @MainActor
    func testCoverImageCacheLoadsAndInvalidates() throws {
        let projectID = UUID()
        let imageURL = try writeTinyPNG(named: "poster.png")
        let bookmark = try SecurityBookmarkService.createReadOnlyBookmark(for: imageURL)

        CoverImageCache.shared.invalidate(for: projectID)
        switch CoverImageCache.shared.loadCover(for: projectID, bookmarkData: bookmark) {
        case .loaded(let image, let fileName, _):
            XCTAssertGreaterThan(image.size.width, 0)
            XCTAssertEqual(fileName, "poster.png")
        case .none, .missing:
            XCTFail("Expected CoverImageCache to load valid PNG")
        }

        try FileManager.default.removeItem(at: imageURL)
        CoverImageCache.shared.invalidate(for: projectID)

        switch CoverImageCache.shared.loadCover(for: projectID, bookmarkData: bookmark) {
        case .missing(let fileName, _):
            XCTAssertEqual(fileName, "poster.png")
        case .none, .loaded:
            XCTFail("Expected CoverImageCache to report missing after invalidation")
        }
    }
}
