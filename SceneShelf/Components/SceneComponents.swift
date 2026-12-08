import SwiftUI
import SwiftData

extension SceneStatus {
    var tint: Color {
        switch self {
        case .draft: return .gray
        case .ready: return .blue
        case .generated: return .orange
        case .approved: return .green
        }
    }
}

/// Capsule label showing a scene's production status.
struct SceneStatusBadge: View {
    let status: SceneStatus

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(status.tint)
                .frame(width: 6, height: 6)
            Text(status.title)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Palette.separator.opacity(0.5), lineWidth: 0.5))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Scene status: \(status.title)")
    }
}

/// Picks the best visual thumbnail for a scene: generated image -> reference image ->
/// location reference image -> media badge or scene-number placeholder.
struct SceneThumbnailView: View {
    let scene: StoryScene
    var maxPixelSize: CGFloat = 480

    private var previewAsset: Asset? {
        scene.generatedAssets.first(where: { $0.kind == .image || $0.kind == .video })
            ?? scene.referenceAssets.first(where: { $0.kind == .image || $0.kind == .video })
            ?? scene.location?.referenceAssets.first(where: { $0.kind == .image })
    }

    private var fallbackMediaAsset: Asset? {
        scene.generatedAssets.first ?? scene.referenceAssets.first
    }

    var body: some View {
        let tint = ProjectTint.color(for: scene.id)
        Group {
            if let asset = previewAsset {
                AssetThumbnailView(asset: asset, maxPixelSize: maxPixelSize)
            } else if let mediaAsset = fallbackMediaAsset {
                ZStack {
                    Rectangle().fill(tint.opacity(0.11))
                    VStack(spacing: 4) {
                        Image(systemName: mediaAsset.kind.symbolName)
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(tint)
                        Text(mediaAsset.fileName)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .padding(.horizontal, Spacing.s)
                    }
                }
            } else {
                ZStack {
                    Rectangle().fill(tint.opacity(0.10))
                    VStack(spacing: 2) {
                        Image(systemName: "film")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(tint.opacity(0.75))
                        Text("#\(scene.sceneNumber)")
                            .font(.system(size: 18, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(tint)
                    }
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Storyboard card representing one `StoryScene`.
struct SceneStoryboardCard: View {
    let scene: StoryScene
    var showProjectName: Bool = false
    var canReorder: Bool = false
    var isFirst: Bool = false
    var isLast: Bool = false
    var onOpen: () -> Void
    var onEdit: () -> Void
    var onDuplicate: () -> Void
    var onMoveEarlier: () -> Void
    var onMoveLater: () -> Void
    var onChangeStatus: (SceneStatus) -> Void
    var onDelete: () -> Void

    @State private var isHovering = false

    private var previewText: String {
        if !scene.summary.isEmpty { return scene.summary }
        if !scene.action.isEmpty { return scene.action }
        return "No scene description yet"
    }

    private var hasText: Bool {
        !scene.summary.isEmpty || !scene.action.isEmpty
    }

    private var populatedPromptCount: Int {
        scene.prompts.filter { !$0.text.isEmpty }.count
    }

    private var totalAssetCount: Int {
        scene.referenceAssets.count + scene.generatedAssets.count
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 0) {
                SceneThumbnailView(scene: scene)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 4) {
                            Text("Scene \(scene.sceneNumber)")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(.regularMaterial, in: Capsule())
                                .overlay(Capsule().strokeBorder(Palette.separator.opacity(0.5), lineWidth: 0.5))

                            if showProjectName, let projectName = scene.project?.name {
                                Text(projectName)
                                    .font(.caption2.weight(.medium))
                                    .lineLimit(1)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(.regularMaterial, in: Capsule())
                                    .overlay(Capsule().strokeBorder(Palette.separator.opacity(0.5), lineWidth: 0.5))
                            }
                        }
                        .padding(Spacing.s)
                    }
                    .overlay(alignment: .topTrailing) {
                        SceneStatusBadge(status: scene.status)
                            .padding(Spacing.s)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if scene.durationSeconds > 0 {
                            Text(SceneDurationFormatter.format(scene.durationSeconds))
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.regularMaterial, in: Capsule())
                                .padding(Spacing.s)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        Divider()
                    }

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(scene.title)
                        .font(.headline)
                        .lineLimit(1)

                    Text(previewText)
                        .font(.callout)
                        .foregroundStyle(hasText ? HierarchicalShapeStyle.secondary : HierarchicalShapeStyle.tertiary)
                        .lineLimit(2, reservesSpace: true)

                    HStack(spacing: Spacing.s) {
                        if let location = scene.location {
                            Label(location.name, systemImage: "map")
                                .lineLimit(1)
                        }
                        if !scene.characters.isEmpty {
                            Label("\(scene.characters.count)", systemImage: "person.2")
                                .help(scene.characters.map(\.name).joined(separator: ", "))
                        }
                        Spacer(minLength: 0)
                        MetricLabel(value: populatedPromptCount, symbolName: "text.quote", label: "prompts")
                        MetricLabel(value: totalAssetCount, symbolName: "photo", label: "assets")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, Spacing.xxs)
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
            sceneContextMenu(
                canReorder: canReorder,
                isFirst: isFirst,
                isLast: isLast,
                currentStatus: scene.status,
                onOpen: onOpen,
                onEdit: onEdit,
                onDuplicate: onDuplicate,
                onMoveEarlier: onMoveEarlier,
                onMoveLater: onMoveLater,
                onChangeStatus: onChangeStatus,
                onDelete: onDelete
            )
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Compact list row representing one `StoryScene`.
struct SceneListRow: View {
    let scene: StoryScene
    var canReorder: Bool = false
    var isFirst: Bool = false
    var isLast: Bool = false
    var onOpen: () -> Void
    var onEdit: () -> Void
    var onDuplicate: () -> Void
    var onMoveEarlier: () -> Void
    var onMoveLater: () -> Void
    var onChangeStatus: (SceneStatus) -> Void
    var onDelete: () -> Void

    @State private var isHovering = false

    private var populatedPromptCount: Int {
        scene.prompts.filter { !$0.text.isEmpty }.count
    }

    private var totalAssetCount: Int {
        scene.referenceAssets.count + scene.generatedAssets.count
    }

    var body: some View {
        HStack(spacing: Spacing.m) {
            if canReorder {
                VStack(spacing: 2) {
                    Button(action: onMoveEarlier) {
                        Image(systemName: "chevron.up")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                    .disabled(isFirst)
                    .help("Move scene earlier")

                    Button(action: onMoveLater) {
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                    .disabled(isLast)
                    .help("Move scene later")
                }
                .foregroundStyle(.secondary)
            }

            Text("#\(scene.sceneNumber)")
                .font(.callout.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .leading)

            SceneThumbnailView(scene: scene, maxPixelSize: 200)
                .frame(width: 76, height: 43)
                .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .strokeBorder(Palette.separator.opacity(0.6), lineWidth: 0.5)
                )

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(scene.title)
                        .font(.headline)
                        .lineLimit(1)

                    HStack(spacing: Spacing.m) {
                        if let location = scene.location {
                            Label(location.name, systemImage: "map")
                                .lineLimit(1)
                        }
                        if !scene.characters.isEmpty {
                            Label(scene.characters.map(\.name).joined(separator: ", "), systemImage: "person.2")
                                .lineLimit(1)
                        }
                        if scene.location == nil && scene.characters.isEmpty && !scene.summary.isEmpty {
                            Text(scene.summary)
                                .lineLimit(1)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: Spacing.m) {
                if scene.durationSeconds > 0 {
                    Text(SceneDurationFormatter.format(scene.durationSeconds))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                MetricLabel(value: populatedPromptCount, symbolName: "text.quote", label: "prompts")
                MetricLabel(value: totalAssetCount, symbolName: "photo", label: "assets")
                SceneStatusBadge(status: scene.status)
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .cardSurface(cornerRadius: Radius.medium, isHighlighted: isHovering)
        .onHover { isHovering = $0 }
        .contextMenu {
            sceneContextMenu(
                canReorder: canReorder,
                isFirst: isFirst,
                isLast: isLast,
                currentStatus: scene.status,
                onOpen: onOpen,
                onEdit: onEdit,
                onDuplicate: onDuplicate,
                onMoveEarlier: onMoveEarlier,
                onMoveLater: onMoveLater,
                onChangeStatus: onChangeStatus,
                onDelete: onDelete
            )
        }
    }
}

@ViewBuilder
private func sceneContextMenu(
    canReorder: Bool,
    isFirst: Bool,
    isLast: Bool,
    currentStatus: SceneStatus,
    onOpen: @escaping () -> Void,
    onEdit: @escaping () -> Void,
    onDuplicate: @escaping () -> Void,
    onMoveEarlier: @escaping () -> Void,
    onMoveLater: @escaping () -> Void,
    onChangeStatus: @escaping (SceneStatus) -> Void,
    onDelete: @escaping () -> Void
) -> some View {
    Button("Open Scene", systemImage: "arrow.right.circle", action: onOpen)
    Button("Edit Scene…", systemImage: "pencil", action: onEdit)
    Button("Duplicate Scene", systemImage: "plus.square.on.square", action: onDuplicate)

    if canReorder {
        Divider()
        Button("Move Earlier", systemImage: "arrow.up", action: onMoveEarlier)
            .disabled(isFirst)
        Button("Move Later", systemImage: "arrow.down", action: onMoveLater)
            .disabled(isLast)
    }

    Menu("Status", systemImage: "tag") {
        ForEach(SceneStatus.allCases) { item in
            Button {
                onChangeStatus(item)
            } label: {
                if currentStatus == item {
                    Label(item.title, systemImage: "checkmark")
                } else {
                    Label(item.title, systemImage: item.symbolName)
                }
            }
        }
    }

    Divider()
    Button("Delete Scene…", systemImage: "trash", role: .destructive, action: onDelete)
}

/// Shared storyboard/list collection for a list of ordered scenes within one project.
struct ProjectScenesCollectionView: View {
    let scenes: [StoryScene]
    let viewMode: SceneViewMode
    let canReorder: Bool
    var showProjectNameOnCards: Bool = false
    let onOpen: (StoryScene) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var editingScene: StoryScene?
    @State private var sceneToDelete: StoryScene?
    @State private var actionErrorMessage: String?

    private let storyboardColumns = [GridItem(.adaptive(minimum: 240, maximum: 340), spacing: Spacing.l)]

    var body: some View {
        Group {
            switch viewMode {
            case .storyboard:
                LazyVGrid(columns: storyboardColumns, alignment: .leading, spacing: Spacing.l) {
                    ForEach(Array(scenes.enumerated()), id: \.element.id) { index, scene in
                        storyboardCard(for: scene, index: index)
                    }
                }
            case .list:
                LazyVStack(spacing: Spacing.s) {
                    ForEach(Array(scenes.enumerated()), id: \.element.id) { index, scene in
                        listRow(for: scene, index: index)
                    }
                }
            }
        }
        .sheet(item: $editingScene) { scene in
            SceneEditorSheet(mode: .edit(scene))
        }
        .deleteSceneConfirmation(scene: $sceneToDelete)
        .alert(
            "Scene Action Failed",
            isPresented: Binding(
                get: { actionErrorMessage != nil },
                set: { if !$0 { actionErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionErrorMessage ?? "")
        }
    }

    @ViewBuilder
    private func storyboardCard(for scene: StoryScene, index: Int) -> some View {
        let card = SceneStoryboardCard(
            scene: scene,
            showProjectName: showProjectNameOnCards,
            canReorder: canReorder,
            isFirst: index == 0,
            isLast: index == scenes.count - 1,
            onOpen: { onOpen(scene) },
            onEdit: { editingScene = scene },
            onDuplicate: { duplicate(scene) },
            onMoveEarlier: { move(scene, by: -1) },
            onMoveLater: { move(scene, by: 1) },
            onChangeStatus: { updateStatus(scene, to: $0) },
            onDelete: { sceneToDelete = scene }
        )

        if canReorder {
            card
                .draggable(scene.id.uuidString)
                .dropDestination(for: String.self) { droppedIDs, _ in
                    reorder(droppedIDs: droppedIDs, target: scene)
                }
        } else {
            card
        }
    }

    @ViewBuilder
    private func listRow(for scene: StoryScene, index: Int) -> some View {
        let row = SceneListRow(
            scene: scene,
            canReorder: canReorder,
            isFirst: index == 0,
            isLast: index == scenes.count - 1,
            onOpen: { onOpen(scene) },
            onEdit: { editingScene = scene },
            onDuplicate: { duplicate(scene) },
            onMoveEarlier: { move(scene, by: -1) },
            onMoveLater: { move(scene, by: 1) },
            onChangeStatus: { updateStatus(scene, to: $0) },
            onDelete: { sceneToDelete = scene }
        )

        if canReorder {
            row
                .draggable(scene.id.uuidString)
                .dropDestination(for: String.self) { droppedIDs, _ in
                    reorder(droppedIDs: droppedIDs, target: scene)
                }
        } else {
            row
        }
    }

    private func reorder(droppedIDs: [String], target: StoryScene) -> Bool {
        guard let raw = droppedIDs.first,
              let draggedID = UUID(uuidString: raw),
              draggedID != target.id else {
            return false
        }
        do {
            try SceneService(context: modelContext).reorderScene(id: draggedID, beforeOrAt: target)
            return true
        } catch {
            actionErrorMessage = error.localizedDescription
            return false
        }
    }

    private func move(_ scene: StoryScene, by offset: Int) {
        do {
            try SceneService(context: modelContext).moveScene(scene, by: offset)
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }

    private func duplicate(_ scene: StoryScene) {
        do {
            try SceneService(context: modelContext).duplicateScene(scene)
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }

    private func updateStatus(_ scene: StoryScene, to status: SceneStatus) {
        do {
            try SceneService(context: modelContext).updateStatus(scene, to: status)
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }
}

struct DeleteSceneConfirmationModifier: ViewModifier {
    @Binding var sceneToDelete: StoryScene?
    var onBeforeDelete: ((StoryScene) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Delete “\(sceneToDelete?.title ?? "Scene")”?",
                isPresented: Binding(
                    get: { sceneToDelete != nil },
                    set: { if !$0 { sceneToDelete = nil } }
                ),
                presenting: sceneToDelete
            ) { scene in
                Button("Delete Scene", role: .destructive) {
                    sceneToDelete = nil
                    onBeforeDelete?(scene)
                    do {
                        try SceneService(context: modelContext).deleteScene(scene)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                Button("Cancel", role: .cancel) { sceneToDelete = nil }
            } message: { scene in
                Text("Scene \(scene.sceneNumber) (“\(scene.title)”) will be removed and remaining scenes renumbered. Existing prompts, characters, locations and original media files on disk are preserved.")
            }
            .alert(
                "Couldn't Delete Scene",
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
    func deleteSceneConfirmation(
        scene: Binding<StoryScene?>,
        onBeforeDelete: ((StoryScene) -> Void)? = nil
    ) -> some View {
        modifier(DeleteSceneConfirmationModifier(sceneToDelete: scene, onBeforeDelete: onBeforeDelete))
    }
}
