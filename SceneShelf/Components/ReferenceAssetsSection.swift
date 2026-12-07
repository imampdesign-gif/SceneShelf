import SwiftUI
import SwiftData
import AppKit

/// Displays a thumbnail for a file-referenced `Asset` using its security-scoped bookmark.
struct AssetImageThumbnail: View {
    let asset: Asset
    var maxPixelSize: CGFloat = 480
    var fallbackSymbol: String = "photo"
    var onStateChange: ((CoverImageCache.LoadState) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @State private var loadState: CoverImageCache.LoadState = .none

    var body: some View {
        ZStack {
            switch loadState {
            case .loaded(let nsImage, _, _):
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
            case .missing:
                Rectangle()
                    .fill(Color.orange.opacity(0.10))
                VStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.orange)
                    Text("Missing")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            case .none:
                Rectangle()
                    .fill(Palette.separator.opacity(0.2))
                Image(systemName: fallbackSymbol)
                    .font(.system(size: 18))
                    .foregroundStyle(.secondary)
            }
        }
        .clipped()
        .task(id: AssetLoadKey(id: asset.id, bookmark: asset.bookmarkData, maxPixelSize: maxPixelSize)) {
            let state = CoverImageCache.shared.loadCover(
                for: asset.id,
                bookmarkData: asset.bookmarkData,
                maxPixelSize: maxPixelSize
            )
            loadState = state
            onStateChange?(state)

            guard asset.modelContext != nil else { return }
            let service = AssetService(context: modelContext)
            switch state {
            case .loaded(_, _, let refreshed):
                if let refreshed {
                    try? service.refreshBookmark(asset, data: refreshed)
                } else if asset.isMissing {
                    try? service.setMissing(asset, isMissing: false)
                }
            case .missing:
                try? service.setMissing(asset, isMissing: true)
            case .none:
                break
            }
        }
    }
}

private struct AssetLoadKey: Hashable {
    let id: UUID
    let bookmark: Data?
    let maxPixelSize: CGFloat
}

/// Reusable gallery for attaching, previewing, relinking and unlinking reference images.
struct ReferenceImagesSection: View {
    let project: Project?
    let assets: [Asset]
    let onAddFiles: ([URL]) -> Void
    let onLinkExisting: ([Asset]) -> Void
    let onRelink: (Asset, URL) -> Void
    let onUnlink: (Asset) -> Void

    @State private var previewAsset: Asset?

    private var linkableProjectImages: [Asset] {
        guard let project else { return [] }
        let attachedIDs = Set(assets.map(\.id))
        return project.assets
            .filter { $0.kind == .image && !attachedIDs.contains($0.id) }
            .sorted { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
    }

    private let columns = [GridItem(.adaptive(minimum: 165, maximum: 220), spacing: Spacing.m)]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(
                title: "Reference Images",
                subtitle: assets.isEmpty ? nil : "\(assets.count) \(assets.count == 1 ? "image" : "images")"
            ) {
                HStack(spacing: Spacing.s) {
                    if !linkableProjectImages.isEmpty {
                        Menu("Link Existing") {
                            ForEach(linkableProjectImages) { asset in
                                Button(asset.fileName) {
                                    onLinkExisting([asset])
                                }
                            }
                        }
                    }
                    Button {
                        let urls = SecurityBookmarkService.pickImageURLs()
                        if !urls.isEmpty {
                            onAddFiles(urls)
                        }
                    } label: {
                        Label("Add Images…", systemImage: "plus")
                    }
                    .disabled(project == nil)
                }
            }

            if assets.isEmpty {
                HStack(spacing: Spacing.m) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 20))
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("No reference images yet")
                            .font(.callout.weight(.medium))
                        Text("Attach reference stills to keep visual appearance consistent. Original files stay where they are.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button("Add Reference Images…") {
                        let urls = SecurityBookmarkService.pickImageURLs()
                        if !urls.isEmpty {
                            onAddFiles(urls)
                        }
                    }
                    .disabled(project == nil)
                }
                .padding(Spacing.m)
                .cardSurface()
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.m) {
                    ForEach(assets) { asset in
                        ReferenceImageCard(
                            asset: asset,
                            onPreview: { previewAsset = asset },
                            onRelink: {
                                if let url = SecurityBookmarkService.pickImageURLs(
                                    title: "Relink “\(asset.fileName)”",
                                    allowMultiple: false
                                ).first {
                                    onRelink(asset, url)
                                }
                            },
                            onRemove: { onUnlink(asset) }
                        )
                    }
                }
            }
        }
        .sheet(item: $previewAsset) { asset in
            ReferenceImagePreviewSheet(asset: asset)
        }
    }
}

private struct ReferenceImageCard: View {
    let asset: Asset
    let onPreview: () -> Void
    let onRelink: () -> Void
    let onRemove: () -> Void

    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onPreview) {
                AssetImageThumbnail(asset: asset, maxPixelSize: 480)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(4.0 / 3.0, contentMode: .fit)
            }
            .buttonStyle(.plain)
            .overlay(alignment: .topTrailing) {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.65))
                }
                .buttonStyle(.plain)
                .padding(Spacing.xs)
                .opacity(isHovering ? 1 : 0)
                .help("Remove reference from this item")
            }

            Divider()

            VStack(alignment: .leading, spacing: 3) {
                Text(asset.fileName)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(asset.lastKnownPath)

                HStack(spacing: Spacing.xs) {
                    if asset.isMissing {
                        Button("Relink…", action: onRelink)
                            .font(.caption2)
                            .buttonStyle(.link)
                    } else {
                        Text(DisplayText.formattedFileSize(asset.fileSize))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if !asset.fileExtension.isEmpty {
                        Text(asset.fileExtension.uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(Spacing.s)
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .cardSurface(cornerRadius: Radius.medium, isHighlighted: isHovering)
        .onHover { isHovering = $0 }
        .contextMenu {
            Button("Preview", systemImage: "eye", action: onPreview)
            if asset.isMissing {
                Button("Relink File…", systemImage: "link", action: onRelink)
            }
            Divider()
            Button("Remove Reference", systemImage: "trash", role: .destructive, action: onRemove)
        }
    }
}

/// High-resolution preview modal for a referenced image asset.
struct ReferenceImagePreviewSheet: View {
    let asset: Asset
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(asset.fileName)
                        .font(.headline)
                    if !asset.lastKnownPath.isEmpty {
                        Text(asset.lastKnownPath)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(Spacing.l)

            Divider()

            AssetImageThumbnail(asset: asset, maxPixelSize: 2048)
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(Spacing.l)
                .background(Palette.windowBackground)

            Divider()

            HStack {
                Text(asset.isMissing ? "Status: Missing" : "Status: Linked in place")
                    .font(.caption)
                    .foregroundStyle(asset.isMissing ? .orange : .secondary)
                Spacer()
                Text(DisplayText.formattedFileSize(asset.fileSize))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.m)
        }
        .frame(minWidth: 640, idealWidth: 760, minHeight: 500, idealHeight: 580)
    }
}

/// Lists all scenes linked to a character or location in persistent order.
struct LinkedScenesSection: View {
    let scenes: [StoryScene]
    let emptyMessage: String

    @Environment(AppNavigation.self) private var navigation

    private var orderedScenes: [StoryScene] {
        scenes.sorted { $0.orderIndex < $1.orderIndex }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(
                title: "Linked Scenes",
                subtitle: orderedScenes.isEmpty ? nil : "\(orderedScenes.count) \(orderedScenes.count == 1 ? "scene" : "scenes")"
            )

            if orderedScenes.isEmpty {
                HStack(spacing: Spacing.m) {
                    Image(systemName: "film.stack")
                        .font(.system(size: 18))
                        .foregroundStyle(.secondary)
                    Text(emptyMessage)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .padding(Spacing.m)
                .cardSurface()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(orderedScenes.enumerated()), id: \.element.id) { index, scene in
                        Button {
                            navigation.openScene(scene)
                        } label: {
                            HStack(spacing: Spacing.m) {
                                Text("Scene \(scene.sceneNumber)")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 68, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(scene.title.isEmpty ? "Untitled Scene" : scene.title)
                                        .font(.callout.weight(.medium))
                                    if !scene.summary.isEmpty {
                                        Text(scene.summary)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 0)
                                SceneStatusBadge(status: scene.status)
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, Spacing.m)
                            .padding(.vertical, Spacing.s)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < orderedScenes.count - 1 {
                            Divider()
                        }
                    }
                }
                .cardSurface()
            }
        }
    }
}

/// Reusable text-detail card with a Copy button (for character traits & location notes).
struct DetailTextCard: View {
    let title: String
    let text: String
    let emptyPlaceholder: String

    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text(title)
                    .font(.callout.weight(.semibold))
                Spacer()
                if !text.isEmpty {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                        copied = true
                        Task {
                            try? await Task.sleep(for: .seconds(1.4))
                            copied = false
                        }
                    } label: {
                        Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
            }

            if text.isEmpty {
                Text(emptyPlaceholder)
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            } else {
                Text(text)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}

/// Form section used inside create/edit sheets to stage reference images before saving.
struct PendingReferenceImagesFormSection: View {
    let existingAssets: [Asset]
    @Binding var removedAssetIDs: Set<UUID>
    @Binding var pendingURLs: [URL]

    private var keptExistingAssets: [Asset] {
        existingAssets.filter { !removedAssetIDs.contains($0.id) }
    }

    var body: some View {
        Section {
            ForEach(keptExistingAssets) { asset in
                HStack(spacing: Spacing.s) {
                    Image(systemName: asset.isMissing ? "exclamationmark.triangle.fill" : "photo")
                        .foregroundStyle(asset.isMissing ? .orange : .secondary)
                    Text(asset.fileName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Remove", role: .destructive) {
                        removedAssetIDs.insert(asset.id)
                    }
                    .buttonStyle(.borderless)
                }
            }

            ForEach(pendingURLs, id: \.self) { url in
                HStack(spacing: Spacing.s) {
                    Image(systemName: "photo.badge.plus")
                        .foregroundStyle(Color.accentColor)
                    Text(url.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Remove", role: .destructive) {
                        pendingURLs.removeAll { $0 == url }
                    }
                    .buttonStyle(.borderless)
                }
            }

            Button {
                let urls = SecurityBookmarkService.pickImageURLs()
                for url in urls where !pendingURLs.contains(url) {
                    pendingURLs.append(url)
                }
            } label: {
                Label("Add Reference Images…", systemImage: "plus")
            }
        } header: {
            Text("Reference Images")
        } footer: {
            Text("You can select multiple images. Originals stay in their current folders.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
