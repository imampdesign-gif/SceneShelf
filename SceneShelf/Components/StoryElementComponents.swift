import SwiftUI
import SwiftData

/// Avatar / thumbnail showing the first reference image or a tinted monogram fallback.
struct StoryElementThumbnail: View {
    let id: UUID
    let monogram: String
    let primaryAsset: Asset?
    let fallbackSymbol: String

    var body: some View {
        let tint = ProjectTint.color(for: id)
        Group {
            if let primaryAsset {
                AssetImageThumbnail(asset: primaryAsset, maxPixelSize: 360, fallbackSymbol: fallbackSymbol)
            } else {
                ZStack {
                    Rectangle().fill(tint.opacity(0.13))
                    Text(monogram)
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .foregroundStyle(tint)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Card representing a `StoryCharacter` in the Characters library or inside a project.
struct CharacterCard: View {
    let character: StoryCharacter
    var showProjectName: Bool = true
    var onOpen: (() -> Void)?
    var onEdit: (() -> Void)?
    var onDelete: (() -> Void)?

    @State private var isHovering = false

    private var summaryLine: String {
        if !character.appearance.isEmpty { return character.appearance }
        if !character.clothing.isEmpty { return character.clothing }
        if !character.notes.isEmpty { return character.notes }
        return "No appearance notes yet"
    }

    private var hasDetails: Bool {
        !character.appearance.isEmpty || !character.clothing.isEmpty || !character.notes.isEmpty
    }

    var body: some View {
        Button {
            onOpen?()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                StoryElementThumbnail(
                    id: character.id,
                    monogram: character.monogram,
                    primaryAsset: character.referenceAssets.first,
                    fallbackSymbol: "person"
                )
                .frame(maxWidth: .infinity)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    if showProjectName, let projectName = character.project?.name {
                        Text(projectName)
                            .font(.caption2.weight(.semibold))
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

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(character.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text(summaryLine)
                        .font(.callout)
                        .foregroundStyle(hasDetails ? HierarchicalShapeStyle.secondary : HierarchicalShapeStyle.tertiary)
                        .lineLimit(2, reservesSpace: true)

                    HStack(spacing: Spacing.m) {
                        MetricLabel(value: character.referenceAssets.count, symbolName: "photo", label: "reference images")
                        MetricLabel(value: character.scenes.count, symbolName: "film.stack", label: "scenes")
                        Spacer(minLength: 0)
                    }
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
            if let onOpen {
                Button("Open Character", systemImage: "arrow.right.circle", action: onOpen)
            }
            if let onEdit {
                Button("Edit Character…", systemImage: "pencil", action: onEdit)
            }
            if let onDelete {
                Divider()
                Button("Delete Character…", systemImage: "trash", role: .destructive, action: onDelete)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Card representing a `StoryLocation` in the Locations library or inside a project.
struct LocationCard: View {
    let location: StoryLocation
    var showProjectName: Bool = true
    var onOpen: (() -> Void)?
    var onEdit: (() -> Void)?
    var onDelete: (() -> Void)?

    @State private var isHovering = false

    private var summaryLine: String {
        if !location.summary.isEmpty { return location.summary }
        if !location.environment.isEmpty { return location.environment }
        if !location.lighting.isEmpty { return location.lighting }
        return "No environment notes yet"
    }

    private var hasDetails: Bool {
        !location.summary.isEmpty || !location.environment.isEmpty || !location.lighting.isEmpty
    }

    var body: some View {
        Button {
            onOpen?()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                StoryElementThumbnail(
                    id: location.id,
                    monogram: location.monogram,
                    primaryAsset: location.referenceAssets.first,
                    fallbackSymbol: "map"
                )
                .frame(maxWidth: .infinity)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    if showProjectName, let projectName = location.project?.name {
                        Text(projectName)
                            .font(.caption2.weight(.semibold))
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

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(location.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text(summaryLine)
                        .font(.callout)
                        .foregroundStyle(hasDetails ? HierarchicalShapeStyle.secondary : HierarchicalShapeStyle.tertiary)
                        .lineLimit(2, reservesSpace: true)

                    HStack(spacing: Spacing.m) {
                        MetricLabel(value: location.referenceAssets.count, symbolName: "photo", label: "reference images")
                        MetricLabel(value: location.scenes.count, symbolName: "film.stack", label: "scenes")
                        Spacer(minLength: 0)
                    }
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
            if let onOpen {
                Button("Open Location", systemImage: "arrow.right.circle", action: onOpen)
            }
            if let onEdit {
                Button("Edit Location…", systemImage: "pencil", action: onEdit)
            }
            if let onDelete {
                Divider()
                Button("Delete Location…", systemImage: "trash", role: .destructive, action: onDelete)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

struct DeleteCharacterConfirmationModifier: ViewModifier {
    @Binding var characterToDelete: StoryCharacter?
    var onBeforeDelete: ((StoryCharacter) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Delete “\(characterToDelete?.name ?? "Character")”?",
                isPresented: Binding(
                    get: { characterToDelete != nil },
                    set: { if !$0 { characterToDelete = nil } }
                ),
                presenting: characterToDelete
            ) { character in
                Button("Delete Character", role: .destructive) {
                    characterToDelete = nil
                    onBeforeDelete?(character)
                    do {
                        try CharacterService(context: modelContext).deleteCharacter(character)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                Button("Cancel", role: .cancel) { characterToDelete = nil }
            } message: { character in
                Text("“\(character.name)” will be unlinked from any scenes. Scenes and original media files on disk are not deleted.")
            }
            .alert(
                "Couldn't Delete Character",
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

struct DeleteLocationConfirmationModifier: ViewModifier {
    @Binding var locationToDelete: StoryLocation?
    var onBeforeDelete: ((StoryLocation) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Delete “\(locationToDelete?.name ?? "Location")”?",
                isPresented: Binding(
                    get: { locationToDelete != nil },
                    set: { if !$0 { locationToDelete = nil } }
                ),
                presenting: locationToDelete
            ) { location in
                Button("Delete Location", role: .destructive) {
                    locationToDelete = nil
                    onBeforeDelete?(location)
                    do {
                        try LocationService(context: modelContext).deleteLocation(location)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                Button("Cancel", role: .cancel) { locationToDelete = nil }
            } message: { location in
                Text("“\(location.name)” will be cleared from any scenes that used it. Scenes and original media files on disk are not deleted.")
            }
            .alert(
                "Couldn't Delete Location",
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
    func deleteCharacterConfirmation(
        character: Binding<StoryCharacter?>,
        onBeforeDelete: ((StoryCharacter) -> Void)? = nil
    ) -> some View {
        modifier(DeleteCharacterConfirmationModifier(characterToDelete: character, onBeforeDelete: onBeforeDelete))
    }

    func deleteLocationConfirmation(
        location: Binding<StoryLocation?>,
        onBeforeDelete: ((StoryLocation) -> Void)? = nil
    ) -> some View {
        modifier(DeleteLocationConfirmationModifier(locationToDelete: location, onBeforeDelete: onBeforeDelete))
    }
}
