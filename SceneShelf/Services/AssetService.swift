import Foundation
import SwiftData

/// Persistence operations for file-referenced `Asset` records.
/// Originals stay on disk untouched; SceneShelf stores metadata and bookmarks only.
struct AssetService {
    let context: ModelContext

    /// Imports image URLs as `Asset` references inside `project` (reusing an existing
    /// non-missing asset in the same project if its path matches).
    @discardableResult
    func importImageReferences(urls: [URL], into project: Project) throws -> [Asset] {
        var imported: [Asset] = []
        var newlyCreated: [Asset] = []

        do {
            for url in urls {
                let path = url.path(percentEncoded: false)
                let fileSize = Self.readFileSize(at: url)
                let bookmark = try SecurityBookmarkService.createReadOnlyBookmark(for: url)

                if let existing = project.assets.first(where: { $0.lastKnownPath == path && $0.kind == .image }) {
                    existing.bookmarkData = bookmark
                    existing.fileSize = fileSize
                    existing.isMissing = false
                    existing.lastVerifiedAt = Date()
                    imported.append(existing)
                } else {
                    let asset = Asset(
                        fileName: url.lastPathComponent,
                        fileExtension: url.pathExtension.lowercased(),
                        kind: .image,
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
        let previousSize = asset.fileSize
        let previousBookmark = asset.bookmarkData
        let previousPath = asset.lastKnownPath
        let previousMissing = asset.isMissing
        let previousVerifiedAt = asset.lastVerifiedAt

        let bookmark = try SecurityBookmarkService.createReadOnlyBookmark(for: url)
        asset.fileName = url.lastPathComponent
        asset.fileExtension = url.pathExtension.lowercased()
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

    private static func readFileSize(at url: URL) -> Int64 {
        SecurityBookmarkService.withSecurityScopedAccess(to: url) { accessedURL in
            let values = try? accessedURL.resourceValues(forKeys: [.fileSizeKey])
            return Int64(values?.fileSize ?? 0)
        }
    }
}
