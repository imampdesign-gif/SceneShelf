import Foundation
import AppKit
import AVFoundation
import CryptoKit
import ImageIO
import QuickLookThumbnailing

/// Generates and caches thumbnail images (memory + app Caches folder) for
/// image, video and audio references without touching the original media files.
@MainActor
final class ThumbnailService {
    static let shared = ThumbnailService()

    private let memoryCache = NSCache<NSString, NSImage>()

    private init() {
        memoryCache.countLimit = 200
    }

    static var diskCacheDirectory: URL {
        URL.cachesDirectory.appending(path: "SceneShelfThumbnails", directoryHint: .isDirectory)
    }

    struct Result {
        let image: NSImage?
        let isMissing: Bool
        let refreshedBookmarkData: Data?
    }

    /// Loads or generates a thumbnail for `asset`, returning availability and any refreshed
    /// bookmark data when macOS reports a stale bookmark.
    func thumbnail(for asset: Asset, maxPixelSize: CGFloat = 480) async -> Result {
        guard let bookmarkData = asset.bookmarkData else {
            return Result(image: nil, isMissing: true, refreshedBookmarkData: nil)
        }

        let key = cacheKey(assetID: asset.id, bookmarkData: bookmarkData, maxPixelSize: maxPixelSize)
        if let cached = memoryCache.object(forKey: key) {
            return Result(image: cached, isMissing: false, refreshedBookmarkData: nil)
        }

        switch SecurityBookmarkService.resolveBookmark(bookmarkData) {
        case .missing, .failed:
            return Result(image: nil, isMissing: true, refreshedBookmarkData: nil)

        case .resolved(let url, let refreshedBookmark):
            if let diskCached = loadFromDiskCache(key: key) {
                memoryCache.setObject(diskCached, forKey: key)
                return Result(image: diskCached, isMissing: false, refreshedBookmarkData: refreshedBookmark)
            }

            let generated = await generateThumbnail(at: url, kind: asset.kind, maxPixelSize: maxPixelSize)
            if let generated {
                memoryCache.setObject(generated, forKey: key)
                saveToDiskCache(generated, key: key)
            }
            return Result(image: generated, isMissing: false, refreshedBookmarkData: refreshedBookmark)
        }
    }

    func invalidate(for assetID: UUID) {
        _ = assetID
        memoryCache.removeAllObjects()
    }

    /// Removes cached thumbnails from memory and app Caches. Original media files are untouched.
    func clearCache() {
        memoryCache.removeAllObjects()
        try? FileManager.default.removeItem(at: Self.diskCacheDirectory)
    }

    func diskCacheSizeBytes() -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: Self.diskCacheDirectory,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true {
                total += Int64(values?.fileSize ?? 0)
            }
        }
        return total
    }

    /// Generates a thumbnail directly from a resolved file URL while holding security-scoped access.
    func generateThumbnail(at url: URL, kind: AssetKind, maxPixelSize: CGFloat) async -> NSImage? {
        switch kind {
        case .image:
            return SecurityBookmarkService.withSecurityScopedAccess(to: url) { accessedURL in
                Self.downsampledImage(at: accessedURL, maxPixelSize: maxPixelSize)
            }
        case .video:
            if let frame = await videoFrameThumbnail(at: url, maxPixelSize: maxPixelSize) {
                return frame
            }
            return await quickLookThumbnail(at: url, maxPixelSize: maxPixelSize)
        case .audio:
            // Audio files may carry embedded artwork; QuickLook returns it when present.
            return await quickLookThumbnail(at: url, maxPixelSize: maxPixelSize)
        }
    }

    private func videoFrameThumbnail(at url: URL, maxPixelSize: CGFloat) async -> NSImage? {
        let didStart = url.startAccessingSecurityScopedResource()
        defer {
            if didStart { url.stopAccessingSecurityScopedResource() }
        }
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
        do {
            let (cgImage, _) = try await generator.image(at: .zero)
            return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        } catch {
            return nil
        }
    }

    private func quickLookThumbnail(at url: URL, maxPixelSize: CGFloat) async -> NSImage? {
        let didStart = url.startAccessingSecurityScopedResource()
        defer {
            if didStart { url.stopAccessingSecurityScopedResource() }
        }
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: maxPixelSize, height: maxPixelSize),
            scale: 1.0,
            representationTypes: .thumbnail
        )
        do {
            let representation = try await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
            return representation.nsImage
        } catch {
            return nil
        }
    }

    private func cacheKey(assetID: UUID, bookmarkData: Data, maxPixelSize: CGFloat) -> NSString {
        let digest = SHA256.hash(data: bookmarkData)
        let hashHex = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        return "\(assetID.uuidString)-\(hashHex)-\(Int(maxPixelSize))" as NSString
    }

    private func diskCacheURL(for key: NSString) -> URL {
        let safe = (key as String).replacingOccurrences(of: "/", with: "_")
        return Self.diskCacheDirectory.appending(path: "\(safe).png", directoryHint: .notDirectory)
    }

    private func loadFromDiskCache(key: NSString) -> NSImage? {
        let fileURL = diskCacheURL(for: key)
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return nil }
        return NSImage(contentsOf: fileURL)
    }

    private func saveToDiskCache(_ image: NSImage, key: NSString) {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            return
        }
        try? FileManager.default.createDirectory(at: Self.diskCacheDirectory, withIntermediateDirectories: true)
        try? png.write(to: diskCacheURL(for: key), options: .atomic)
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
