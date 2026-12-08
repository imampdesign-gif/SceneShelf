import Foundation
import SwiftData
import UniformTypeIdentifiers

/// Persistence operations for file-referenced `Asset` records.
/// Originals stay on disk untouched; SceneShelf stores metadata and bookmarks only.
struct AssetService {
    let context: ModelContext

    /// Imports image URLs as `Asset` references inside `project`.
    @discardableResult
    func importImageReferences(urls: [URL], into project: Project) throws -> [Asset] {
        try importMediaReferences(urls: urls, into: project, forcedKind: .image)
    }

    /// Imports image, video or audio URLs as `Asset` references inside `project`,
    /// reusing an existing asset in the same project if its path and kind match.
    @discardableResult
    func importMediaReferences(urls: [URL], into project: Project, forcedKind: AssetKind? = nil) throws -> [Asset] {
        var imported: [Asset] = []
        var newlyCreated: [Asset] = []

        do {
            for url in urls {
                let path = url.path(percentEncoded: false)
                let kind = forcedKind ?? Self.detectKind(for: url)
                let fileSize = Self.readFileSize(at: url)
                let bookmark = try SecurityBookmarkService.createReadOnlyBookmark(for: url)

                if let existing = project.assets.first(where: { $0.lastKnownPath == path && $0.kind == kind }) {
                    existing.bookmarkData = bookmark
                    existing.fileSize = fileSize
                    existing.isMissing = false
                    existing.lastVerifiedAt = Date()
                    imported.append(existing)
                } else {
                    let asset = Asset(
                        fileName: url.lastPathComponent,
                        fileExtension: url.pathExtension.lowercased(),
                        kind: kind,
                        fileSize: fileSize,
                        bookmarkData: bookmark,
                        lastKnownPath: path
                    )
                    asset.lastVerifiedAt = Date()
                    asset.isMissing = false
                    context.insert(asset)
                    project.assets.append(asset)
                    newlyCreated.append(asset)
                    imported.append(asset)
                }
            }
            if !imported.isEmpty {
                project.touch()
                try context.save()
            }
            return imported
        } catch {
            for asset in newlyCreated {
                context.delete(asset)
            }
            throw error
        }
    }

    /// Relinks a missing or moved asset to a user-selected replacement URL.
    func relinkAsset(_ asset: Asset, to url: URL) throws {
        let previousName = asset.fileName
        let previousExt = asset.fileExtension
        let previousKindRaw = asset.kindRaw
        let previousSize = asset.fileSize
        let previousBookmark = asset.bookmarkData
        let previousPath = asset.lastKnownPath
        let previousMissing = asset.isMissing
        let previousVerifiedAt = asset.lastVerifiedAt

        let bookmark = try SecurityBookmarkService.createReadOnlyBookmark(for: url)
        asset.fileName = url.lastPathComponent
        asset.fileExtension = url.pathExtension.lowercased()
        asset.kind = Self.detectKind(for: url)
        asset.fileSize = Self.readFileSize(at: url)
        asset.bookmarkData = bookmark
        asset.lastKnownPath = url.path(percentEncoded: false)
        asset.isMissing = false
        asset.lastVerifiedAt = Date()
        asset.project?.touch()

        do {
            try context.save()
        } catch {
            asset.fileName = previousName
            asset.fileExtension = previousExt
            asset.kindRaw = previousKindRaw
            asset.fileSize = previousSize
            asset.bookmarkData = previousBookmark
            asset.lastKnownPath = previousPath
            asset.isMissing = previousMissing
            asset.lastVerifiedAt = previousVerifiedAt
            throw error
        }
    }

    /// Updates bookmark data after macOS resolves a stale bookmark.
    func refreshBookmark(_ asset: Asset, data: Data) throws {
        asset.bookmarkData = data
        asset.isMissing = false
        asset.lastVerifiedAt = Date()
        try context.save()
    }

    /// Marks an asset as missing when its bookmark can no longer be resolved.
    func setMissing(_ asset: Asset, isMissing: Bool) throws {
        guard asset.isMissing != isMissing else { return }
        asset.isMissing = isMissing
        asset.lastVerifiedAt = Date()
        try context.save()
    }

    struct VerificationReport: Equatable {
        var checkedCount: Int = 0
        var availableCount: Int = 0
        var missingCount: Int = 0
        var refreshedBookmarksCount: Int = 0
    }

    /// Re-verifies stored bookmarks against disk, refreshes stale bookmarks and
    /// updates missing flags without altering original media files.
    @discardableResult
    func verifyAssets(_ assets: [Asset]) throws -> VerificationReport {
        var report = VerificationReport()
        for asset in assets {
            report.checkedCount += 1
            asset.lastVerifiedAt = Date()

            guard let data = asset.bookmarkData else {
                asset.isMissing = true
                report.missingCount += 1
                continue
            }

            switch SecurityBookmarkService.resolveBookmark(data) {
            case .resolved(let url, let refreshed):
                asset.isMissing = false
                asset.fileSize = Self.readFileSize(at: url)
                if let refreshed {
                    asset.bookmarkData = refreshed
                    report.refreshedBookmarksCount += 1
                }
                report.availableCount += 1
            case .missing, .failed:
                asset.isMissing = true
                report.missingCount += 1
            }
        }
        try context.save()
        return report
    }

    /// Removes the asset reference record from SceneShelf. Never touches the original file on disk.
    func deleteAssetReference(_ asset: Asset) throws {
        let project = asset.project
        context.delete(asset)
        project?.touch()
        try context.save()
    }

    static func detectKind(for url: URL) -> AssetKind {
        let ext = url.pathExtension
        if let utType = UTType(filenameExtension: ext) {
            if utType.conforms(to: .movie) || utType.conforms(to: .video) {
                return .video
            }
            if utType.conforms(to: .audio) {
                return .audio
            }
            if utType.conforms(to: .image) {
                return .image
            }
        }
        return .image
    }

    private static func readFileSize(at url: URL) -> Int64 {
        SecurityBookmarkService.withSecurityScopedAccess(to: url) { accessedURL in
            let values = try? accessedURL.resourceValues(forKeys: [.fileSizeKey])
            return Int64(values?.fileSize ?? 0)
        }
    }
}
