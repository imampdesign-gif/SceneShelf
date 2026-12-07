import SwiftUI

/// Honest placeholder for sections scheduled in a later development phase.
struct PlannedSectionView: View {
    let item: SidebarItem
    let phase: Int
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label(item.title, systemImage: item.symbolName)
        } description: {
            VStack(spacing: Spacing.s) {
                Text(message)
                Text("Planned for Phase \(phase)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Spacing.s)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: Capsule())
            }
        }
        .navigationTitle(item.title)
    }
}
