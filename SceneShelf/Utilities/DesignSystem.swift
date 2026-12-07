import SwiftUI
import AppKit

/// Spacing scale used throughout the interface.
enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 6
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

/// Corner radii used throughout the interface.
enum Radius {
    static let small: CGFloat = 6
    static let medium: CGFloat = 8
    static let large: CGFloat = 12
}

/// Semantic colors backed by AppKit system colors so both appearances stay native.
enum Palette {
    static let cardBackground = Color(nsColor: .controlBackgroundColor)
    static let separator = Color(nsColor: .separatorColor)
    static let windowBackground = Color(nsColor: .windowBackgroundColor)
}

/// Stable, muted tint used for project covers without an image.
enum ProjectTint {
    private static let palette: [Color] = [.indigo, .teal, .orange, .pink, .blue, .green, .purple, .brown]

    static func color(for id: UUID) -> Color {
        let bytes = id.uuid
        let seed = Int(bytes.0) ^ Int(bytes.7) ^ Int(bytes.15)
        return palette[seed % palette.count]
    }
}

/// User-selectable appearance, applied app-wide through `NSApp.appearance`.
enum AppearancePreference: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    static let storageKey = "appearancePreference"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    @MainActor
    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
