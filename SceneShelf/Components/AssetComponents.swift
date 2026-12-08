import SwiftUI
import SwiftData

extension AssetKind {
    var tint: Color {
        switch self {
        case .image: return .blue
        case .video: return .purple
        case .audio: return .teal
        }
    }
}

extension Asset {
    var totalConnectionCount: Int {
        referencedByScenes.count
            + generatedForScenes.count
            + referencedByCharacters.count
            + referencedByLocations.count
    }
}

/// Grid card for one `Asset` reference inside the Asset Manager or Project Detail.
struct AssetCard: View {
    let asset: Asset
    var showProjectName: Bool = true
    let onOpen: () -> Void
    let onRelink: () -> Void
    let onDelete: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 0) {
                AssetThumbnailView(asset: asset, maxPixelSize: 480)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16.0 / 10.0, contentMode: .fit)
                    .overlay(alignment: .topLeading) {
                        Label(asset.kind.title, systemImage: asset.kind.symbolName)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.regularMaterial, in: Capsule())
                            .overlay(Capsule().strokeBorder(Palette.separator.opacity(0.5), lineWidth: 0.5))
                            .padding(Spacing.s)
                    }
                    .overlay(alignment: .topTrailing) {
                        if asset.isMissing {
                            Label("Missing", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(.regularMaterial, in: Capsule())
                                .padding(Spacing.s)
                        } else if showProjectName, let projectName = asset.project?.name {
                            Text(projectName)
                                .font(.caption2.weight(.medium))
                                .lineLimit(1)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(.regularMaterial, in: Capsule())
                                .overlay(Capsule().strokeBorder(Palette.separator.opacity(0.5), lineWidth: 0.5))
                                .padding(Spacing.s)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        Divider()
                    }

                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(asset.fileName)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(asset.lastKnownPath)

                    HStack(spacing: Spacing.s) {
                        if asset.isMissing {
                            Text("Missing file")
                                .foregroundStyle(.orange)
                        } else {
                            Text(DisplayText.formattedFileSize(asset.fileSize))
                                .foregroundStyle(.secondary)
                        }
                        if !asset.fileExtension.isEmpty {
                            Text("· \(asset.fileExtension.uppercased())")
                                .foregroundStyle(.tertiary)
                        }
                        Spacer(minLength: 0)
                        MetricLabel(value: asset.totalConnectionCount, symbolName: "link", label: "links")
                    }
                    .font(.caption)
                }
                .padding(Spacing.m)
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
            .cardSurface(isHighlighted: isHovering)
            .shadow(color: .black.opacity(isHovering ? 0.08 : 0), radius: 10, y: 3)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .contextMenu {
            Button("Open & Preview", systemImage: "eye", action: onOpen)
            Button(asset.isMissing ? "Relink Missing File…" : "Relink File…", systemImage: "link", action: onRelink)
            Divider()
            Button("Remove Reference…", systemImage: "trash", role: .destructive, action: onDelete)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

struct DeleteAssetConfirmationModifier: ViewModifier {
    @Binding var assetToDelete: Asset?
    var onBeforeDelete: ((Asset) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Remove “\(assetToDelete?.fileName ?? "Asset")”?",
                isPresented: Binding(
                    get: { assetToDelete != nil },
                    set: { if !$0 { assetToDelete = nil } }
                ),
                presenting: assetToDelete
            ) { asset in
                Button("Remove Reference", role: .destructive) {
                    assetToDelete = nil
                    onBeforeDelete?(asset)
                    do {
                        try AssetService(context: modelContext).deleteAssetReference(asset)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                Button("Cancel", role: .cancel) { assetToDelete = nil }
            } message: { asset in
                Text("This removes the reference to “\(asset.fileName)” from SceneShelf and unlinks it from \(asset.totalConnectionCount) connection(s). The original file on disk will not be moved or deleted.")
            }
            .alert(
                "Couldn't Remove Reference",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
    }
}

extension View {
    func deleteAssetConfirmation(
        asset: Binding<Asset?>,
        onBeforeDelete: ((Asset) -> Void)? = nil
    ) -> some View {
        modifier(DeleteAssetConfirmationModifier(assetToDelete: asset, onBeforeDelete: onBeforeDelete))
    }
}
