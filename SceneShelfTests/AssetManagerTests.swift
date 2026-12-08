import XCTest
import SwiftData
@testable import SceneShelf

final class AssetManagerTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        container = try AppModelContainer.makeInMemory()
        context = ModelContext(container)
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appending(path: "SceneShelfPhase6Tests-\(UUID().uuidString)", directoryHint: .isDirectory)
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

    private func writeBytes(_ bytes: [UInt8], named fileName: String) throws -> URL {
        let url = temporaryDirectory.appending(path: fileName, directoryHint: .notDirectory)
        try Data(bytes).write(to: url)
        return url
    }

    func testImportMediaReferencesDetectsKindsAndPreservesOriginals() throws {
        let project = try ProjectService(context: context).createProject(name: "Media")
        let img = try writeTinyPNG(named: "frame.png")
        let vid = try writeBytes([0x00, 0x00, 0x01], named: "clip.mp4")
        let aud = try writeBytes([0x49, 0x44, 0x33], named: "voice.mp3")

        let imported = try AssetService(context: context).importMediaReferences(urls: [img, vid, aud], into: project)

        XCTAssertEqual(imported.count, 3)
        XCTAssertEqual(imported.map(\.kind), [.image, .video, .audio])
        XCTAssertEqual(imported.map(\.fileExtension), ["png", "mp4", "mp3"])
        XCTAssertTrue(imported.allSatisfy { !$0.isMissing && $0.fileSize > 0 && $0.bookmarkData != nil })
        XCTAssertTrue(FileManager.default.fileExists(atPath: img.path(percentEncoded: false)))
        XCTAssertTrue(FileManager.default.fileExists(atPath: vid.path(percentEncoded: false)))
        XCTAssertTrue(FileManager.default.fileExists(atPath: aud.path(percentEncoded: false)))
    }

    func testVerifyAssetsDetectsMissingFilesAndRelinksCleanly() throws {
        let project = try ProjectService(context: context).createProject(name: "Verify")
        let img1 = try writeTinyPNG(named: "missing.png")
        let img2 = try writeTinyPNG(named: "replacement.png")

        let service = AssetService(context: context)
        let imported = try service.importMediaReferences(urls: [img1], into: project)
        let asset = try XCTUnwrap(imported.first)

        let scene = try SceneService(context: context).createScene(in: project, title: "Shot 1")
        try SceneService(context: context).attachAssets([asset], to: scene, role: .reference)

        try FileManager.default.removeItem(at: img1)

        let report = try service.verifyAssets([asset])
        XCTAssertEqual(report.checkedCount, 1)
        XCTAssertEqual(report.missingCount, 1)
        XCTAssertEqual(report.availableCount, 0)
        XCTAssertTrue(asset.isMissing)

        try service.relinkAsset(asset, to: img2)
        XCTAssertFalse(asset.isMissing)
        XCTAssertEqual(asset.fileName, "replacement.png")
        XCTAssertEqual(scene.referenceAssets.map(\.id), [asset.id], "Relinking must preserve existing scene connections")
    }

    func testDeleteAssetReferenceDoesNotDeleteOriginalFileOrLinkedScene() throws {
        let project = try ProjectService(context: context).createProject(name: "DeleteRef")
        let img = try writeTinyPNG(named: "keep-on-disk.png")
        let service = AssetService(context: context)
        let asset = try XCTUnwrap(try service.importMediaReferences(urls: [img], into: project).first)
        let scene = try SceneService(context: context).createScene(in: project, title: "Scene")
        try SceneService(context: context).attachAssets([asset], to: scene, role: .generated)

        try service.deleteAssetReference(asset)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Asset>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<StoryScene>()), 1)
        XCTAssertTrue(scene.generatedAssets.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: img.path(percentEncoded: false)), "Original file must never be deleted")
    }

    @MainActor
    func testThumbnailServiceGeneratesAndCachesImageThumbnail() async throws {
        let project = try ProjectService(context: context).createProject(name: "Thumbs")
        let img = try writeTinyPNG(named: "thumb-source.png")
        let asset = try XCTUnwrap(try AssetService(context: context).importImageReferences(urls: [img], into: project).first)

        ThumbnailService.shared.invalidate(for: asset.id)
        let result = await ThumbnailService.shared.thumbnail(for: asset, maxPixelSize: 256)
        XCTAssertFalse(result.isMissing)
        XCTAssertNotNil(result.image)
    }
}
