import Foundation
import AppKit
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

/// Result of resolving a stored security-scoped bookmark.
enum BookmarkResolution {
    case resolved(url: URL, refreshedBookmarkData: Data?)
    case missing(lastKnownName: String?, lastKnownPath: String?)
    case failed(Error)
}

/// Creates, resolves and accesses security-scoped bookmarks without ever
/// moving, renaming, modifying or copying the user's original files.
enum SecurityBookmarkService {
    /// Creates a read-only security-scoped bookmark for a user-selected file URL.
    static func createReadOnlyBookmark(for url: URL) throws -> Data {
        try url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: [.nameKey, .pathKey],
            relativeTo: nil
        )
    }

    /// Resolves a stored security-scoped bookmark. When macOS marks the bookmark
    /// stale, attempts to produce refreshed bookmark data for the caller to save.
    static func resolveBookmark(_ data: Data) -> BookmarkResolution {
        do {
            var isStale = false
            let url = try URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )

            let exists = withSecurityScopedAccess(to: url) { accessedURL in
                FileManager.default.fileExists(atPath: accessedURL.path(percentEncoded: false))
            }
            guard exists else {
                let info = metadata(fromBookmarkData: data)
                return .missing(
                    lastKnownName: info.name ?? url.lastPathComponent,
                    lastKnownPath: info.path ?? url.path(percentEncoded: false)
                )
            }

            var refreshedData: Data?
            if isStale {
                refreshedData = withSecurityScopedAccess(to: url) { accessedURL in
                    try? createReadOnlyBookmark(for: accessedURL)
                }
            }
            return .resolved(url: url, refreshedBookmarkData: refreshedData)
        } catch {
            let info = metadata(fromBookmarkData: data)
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain &&
                (nsError.code == NSFileReadNoSuchFileError || nsError.code == NSFileNoSuchFileError) {
                return .missing(lastKnownName: info.name, lastKnownPath: info.path)
            }
            if info.name != nil || info.path != nil {
                return .missing(lastKnownName: info.name, lastKnownPath: info.path)
            }
            return .failed(error)
        }
    }

    /// Runs `work` while holding security-scoped access to `url`, and guarantees
    /// `stopAccessingSecurityScopedResource()` is called before returning.
    static func withSecurityScopedAccess<T>(to url: URL, _ work: (URL) throws -> T) rethrows -> T {
        let didStart = url.startAccessingSecurityScopedResource()
        defer {
            if didStart {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try work(url)
    }

    /// Reads the last known file name and path embedded in bookmark data without
    /// requiring the target file to exist.
    static func metadata(fromBookmarkData data: Data) -> (name: String?, path: String?) {
        let values = NSURL.resourceValues(forKeys: [.nameKey, .pathKey], fromBookmarkData: data)
        return (values?[.nameKey] as? String, values?[.pathKey] as? String)
    }

    /// Presents a native open panel for choosing a single image file.
    @MainActor
    static func pickCoverImage() -> URL? {
        pickImageURLs(
            title: "Choose Cover Image",
            message: "SceneShelf references the original image in place without copying or moving it.",
            allowMultiple: false
        ).first
    }

    /// Presents a native open panel for choosing one or more reference images.
    @MainActor
    static func pickImageURLs(
        title: String = "Add Reference Images",
        message: String = "SceneShelf references your original images in place without moving or copying them.",
        allowMultiple: Bool = true
    ) -> [URL] {
        pickMediaURLs(
            title: title,
            message: message,
            contentTypes: [.image],
            allowMultiple: allowMultiple
        )
    }

    /// Presents a native open panel for choosing images, videos or audio files.
    @MainActor
    static func pickMediaURLs(
        title: String = "Link Media Files",
        message: String = "SceneShelf stores file references only — original files are never moved, renamed or copied.",
        contentTypes: [UTType] = [.image, .movie, .video, .audio],
        allowMultiple: Bool = true
    ) -> [URL] {
        let panel = NSOpenPanel()
        panel.title = title
        panel.message = message
        panel.prompt = "Choose"
        panel.allowedContentTypes = contentTypes
        panel.allowsMultipleSelection = allowMultiple
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        return panel.runModal() == .OK ? panel.urls : []
    }
}

/// Loads and caches downsampled images from security-scoped bookmarks for project
/// covers and reference asset thumbnails.
@MainActor
final class CoverImageCache {
    static let shared = CoverImageCache()

    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 128
    }

    enum LoadState {
        case none
        case loaded(NSImage, fileName: String?, refreshedBookmarkData: Data?)
        case missing(fileName: String?, path: String?)
    }

    func loadCover(for ownerID: UUID, bookmarkData: Data?, maxPixelSize: CGFloat = 720) -> LoadState {
        guard let bookmarkData else { return .none }

        let key = cacheKey(ownerID: ownerID, bookmarkData: bookmarkData, maxPixelSize: maxPixelSize)
        if let cached = cache.object(forKey: key) {
            let info = SecurityBookmarkService.metadata(fromBookmarkData: bookmarkData)
            return .loaded(cached, fileName: info.name, refreshedBookmarkData: nil)
        }

        switch SecurityBookmarkService.resolveBookmark(bookmarkData) {
        case .resolved(let url, let refreshedBookmarkData):
            let image = SecurityBookmarkService.withSecurityScopedAccess(to: url) { accessedURL in
                Self.downsampledImage(at: accessedURL, maxPixelSize: maxPixelSize)
            }
            if let image {
                cache.setObject(image, forKey: key)
                return .loaded(image, fileName: url.lastPathComponent, refreshedBookmarkData: refreshedBookmarkData)
            }
            return .missing(fileName: url.lastPathComponent, path: url.path(percentEncoded: false))

        case .missing(let name, let path):
            return .missing(fileName: name, path: path)

        case .failed:
            return .missing(fileName: nil, path: nil)
        }
    }

    func invalidate(for ownerID: UUID) {
        _ = ownerID
        cache.removeAllObjects()
    }

    private func cacheKey(ownerID: UUID, bookmarkData: Data, maxPixelSize: CGFloat) -> NSString {
        let digest = SHA256.hash(data: bookmarkData)
        let hashHex = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        return "\(ownerID.uuidString)-\(hashHex)-\(Int(maxPixelSize))" as NSString
    }

    private static func downsampledImage(at url: URL, maxPixelSize: CGFloat) -> NSImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else {
            return nil
        }
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
