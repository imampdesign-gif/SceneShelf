import Foundation

extension Project {
    /// One or two uppercase initials used on placeholder covers.
    var monogram: String {
        let words = name
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == "—" })
            .prefix(2)
        let letters = words.compactMap { $0.first }.map { String($0).uppercased() }
        return letters.isEmpty ? "?" : letters.joined()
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
