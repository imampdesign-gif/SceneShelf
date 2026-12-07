import Foundation

extension Project {
    /// One or two uppercase initials used on placeholder covers.
    var monogram: String {
        DisplayText.monogram(from: name)
    }
}

extension StoryCharacter {
    var monogram: String {
        DisplayText.monogram(from: name)
    }
}

extension StoryLocation {
    var monogram: String {
        DisplayText.monogram(from: name)
    }
}

enum DisplayText {
    static func monogram(from value: String) -> String {
        let words = value
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == "—" })
            .prefix(2)
        let letters = words.compactMap { $0.first }.map { String($0).uppercased() }
        return letters.isEmpty ? "?" : letters.joined()
    }

    static func formattedFileSize(_ byteCount: Int64) -> String {
        guard byteCount > 0 else { return "—" }
        return ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
    }
}

enum AppInfo {
    static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(version) (\(build))"
    }
}
