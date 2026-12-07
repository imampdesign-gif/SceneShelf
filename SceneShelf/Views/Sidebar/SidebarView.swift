import SwiftUI
import SwiftData

struct SidebarView: View {
    @Binding var selection: SidebarItem?

    @Query private var projects: [Project]
    @Query private var characters: [StoryCharacter]
    @Query private var locations: [StoryLocation]
    @Query private var scenes: [StoryScene]
    @Query private var assets: [Asset]
    @Query private var prompts: [Prompt]

    var body: some View {
        List(selection: $selection) {
            Section {
                row(for: .dashboard)
            }
            Section("Library") {
                ForEach(SidebarItem.librarySections) { item in
                    row(for: item)
                }
            }
            Section("App") {
                row(for: .settings)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            LocalLibraryFooter()
        }
    }

    private func row(for item: SidebarItem) -> some View {
        Label(item.title, systemImage: item.symbolName)
            .badge(count(for: item))
            .tag(item)
    }

    private func count(for item: SidebarItem) -> Int {
        switch item {
        case .projects: return projects.count
        case .characters: return characters.count
        case .locations: return locations.count
        case .scenes: return scenes.count
        case .assets: return assets.count
        case .prompts: return prompts.count
        case .dashboard, .settings: return 0
        }
    }
}

/// Small reassurance that the library lives on this Mac.
private struct LocalLibraryFooter: View {
    var body: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "internaldrive")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text("Local Library")
                    .font(.caption.weight(.semibold))
                Text("Stored on this Mac")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
        .overlay(alignment: .top) {
            Divider()
        }
        .accessibilityElement(children: .combine)
    }
}
