import SwiftUI
import SwiftData
import AppKit
import AVKit
import AVFoundation

/// Holds an active security-scoped resource token and releases it automatically.
private final class SecurityScopeToken {
    let url: URL
    private var isActive: Bool

    init(url: URL) {
        self.url = url
        self.isActive = url.startAccessingSecurityScopedResource()
    }

    func release() {
        guard isActive else { return }
        isActive = false
        url.stopAccessingSecurityScopedResource()
    }

    deinit {
        release()
    }
}

/// Manages media preview state for images, videos and audio while scoping
/// security-scoped file access strictly to the active preview session.
@MainActor
@Observable
final class MediaPreviewSession {
    enum Content {
        case loading
        case image(NSImage)
        case video(AVPlayer)
        case audio(AVPlayer)
        case missing
    }

    var content: Content = .loading
    var refreshedBookmarkData: Data?
    var resolvedMissingState: Bool?

    private var scopeToken: SecurityScopeToken?
    private var activePlayer: AVPlayer?

    func load(asset: Asset) async {
        stop()
        content = .loading
        refreshedBookmarkData = nil
        resolvedMissingState = nil

        guard let bookmarkData = asset.bookmarkData else {
            content = .missing
            resolvedMissingState = true
            return
        }

        switch SecurityBookmarkService.resolveBookmark(bookmarkData) {
        case .missing, .failed:
            content = .missing
            resolvedMissingState = true

        case .resolved(let url, let refreshed):
            refreshedBookmarkData = refreshed
            resolvedMissingState = false

            switch asset.kind {
            case .image:
                let image = await ThumbnailService.shared.generateThumbnail(at: url, kind: .image, maxPixelSize: 2200)
                if let image {
                    content = .image(image)
                } else {
                    content = .missing
                    resolvedMissingState = true
                }

            case .video:
                let token = SecurityScopeToken(url: url)
                let player = AVPlayer(url: url)
                self.scopeToken = token
                self.activePlayer = player
                content = .video(player)

            case .audio:
                let token = SecurityScopeToken(url: url)
                let player = AVPlayer(url: url)
                self.scopeToken = token
                self.activePlayer = player
                content = .audio(player)
            }
        }
    }

    func stop() {
        activePlayer?.pause()
        activePlayer?.replaceCurrentItem(with: nil)
        activePlayer = nil
        scopeToken?.release()
        scopeToken = nil
    }
}

/// Native preview player for image, video and audio `Asset` references.
struct MediaPreviewView: View {
    let asset: Asset
    var onRelink: (() -> Void)?

    @Environment(\.modelContext) private var modelContext
    @State private var session = MediaPreviewSession()

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.large, style: .continuous)
                .fill(Palette.windowBackground)

            switch session.content {
            case .loading:
                ProgressView("Loading preview…")

            case .image(let nsImage):
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .padding(Spacing.m)

            case .video(let player):
                VideoPlayer(player: player)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                    .padding(Spacing.xs)

            case .audio(let player):
                VStack(spacing: Spacing.l) {
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.14))
                            .frame(width: 84, height: 84)
                        Image(systemName: "waveform")
                            .font(.system(size: 32, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                    }
                    Text(asset.fileName)
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    VideoPlayer(player: player)
                        .frame(height: 64)
                        .frame(maxWidth: 460)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                }
                .padding(Spacing.xl)

            case .missing:
                VStack(spacing: Spacing.m) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.orange)
                    Text("Original file unavailable")
                        .font(.headline)
                    if !asset.lastKnownPath.isEmpty {
                        Text(asset.lastKnownPath)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .frame(maxWidth: 480)
                    }
                    if let onRelink {
                        Button("Relink File…", action: onRelink)
                            .buttonStyle(.borderedProminent)
                    }
                }
                .padding(Spacing.xl)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: Radius.large, style: .continuous)
                .strokeBorder(Palette.separator, lineWidth: 1)
        )
        .task(id: PreviewTaskKey(id: asset.id, bookmark: asset.bookmarkData)) {
            await session.load(asset: asset)
            guard asset.modelContext != nil else { return }
            let service = AssetService(context: modelContext)
            if let refreshed = session.refreshedBookmarkData {
                try? service.refreshBookmark(asset, data: refreshed)
            } else if let isMissing = session.resolvedMissingState {
                try? service.setMissing(asset, isMissing: isMissing)
            }
        }
        .onDisappear {
            session.stop()
        }
    }
}

private struct PreviewTaskKey: Hashable {
    let id: UUID
    let bookmark: Data?
}

/// Thumbnail view powered by `ThumbnailService` (handles images, video frames and audio art).
struct AssetThumbnailView: View {
    let asset: Asset
    var maxPixelSize: CGFloat = 480

    @Environment(\.modelContext) private var modelContext
    @State private var thumbnailImage: NSImage?
    @State private var resolvedMissing: Bool = false

    var body: some View {
        ZStack {
            if let thumbnailImage {
                Image(nsImage: thumbnailImage)
                    .resizable()
                    .scaledToFill()
            } else if resolvedMissing || asset.isMissing {
                Rectangle().fill(Color.orange.opacity(0.10))
                VStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.orange)
                    Text("Missing")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            } else {
                Rectangle().fill(asset.kind.tint.opacity(0.10))
                VStack(spacing: 4) {
                    Image(systemName: asset.kind.symbolName)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(asset.kind.tint)
                    if !asset.fileExtension.isEmpty {
                        Text(asset.fileExtension.uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .clipped()
        .task(id: PreviewTaskKey(id: asset.id, bookmark: asset.bookmarkData)) {
            let result = await ThumbnailService.shared.thumbnail(for: asset, maxPixelSize: maxPixelSize)
            thumbnailImage = result.image
            resolvedMissing = result.isMissing

            guard asset.modelContext != nil else { return }
            let service = AssetService(context: modelContext)
            if let refreshed = result.refreshedBookmarkData {
                try? service.refreshBookmark(asset, data: refreshed)
            } else if asset.isMissing != result.isMissing {
                try? service.setMissing(asset, isMissing: result.isMissing)
            }
        }
    }
}
