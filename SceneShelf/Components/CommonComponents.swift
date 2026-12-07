import SwiftUI

/// Rounded, hairline-bordered surface used for cards and tiles.
struct CardSurface: ViewModifier {
    var cornerRadius: CGFloat = Radius.large
    var isHighlighted = false

    func body(content: Content) -> some View {
        content
            .background(Palette.cardBackground, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Palette.separator.opacity(isHighlighted ? 1 : 0.7), lineWidth: 1)
            )
    }
}

extension View {
    func cardSurface(cornerRadius: CGFloat = Radius.large, isHighlighted: Bool = false) -> some View {
        modifier(CardSurface(cornerRadius: cornerRadius, isHighlighted: isHighlighted))
    }
}

/// Section title with optional subtitle and trailing accessory.
struct SectionHeader<Accessory: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text(title)
                .font(.title3.weight(.semibold))
            if let subtitle {
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: Spacing.s)
            accessory()
        }
    }
}

extension SectionHeader where Accessory == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle, accessory: { EmptyView() })
    }
}

/// Compact metric tile for the dashboard.
struct StatTile: View {
    let title: String
    let value: Int
    let symbolName: String
    let tint: Color

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(value, format: .number)
                    .font(.system(size: 20, weight: .semibold).monospacedDigit())
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.m)
        .cardSurface()
        .accessibilityElement(children: .combine)
    }
}

/// Small icon + number used in card footers.
struct MetricLabel: View {
    let value: Int
    let symbolName: String
    let label: String

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbolName)
                .imageScale(.small)
            Text(value, format: .number)
                .monospacedDigit()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .help("\(value) \(label)")
        .accessibilityLabel("\(value) \(label)")
    }
}
