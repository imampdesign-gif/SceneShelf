import Foundation

enum SceneViewMode: String, CaseIterable, Identifiable {
    case storyboard
    case list

    var id: String { rawValue }

    var title: String {
        switch self {
        case .storyboard: return "Storyboard"
        case .list: return "List"
        }
    }

    var symbolName: String {
        switch self {
        case .storyboard: return "rectangle.grid.2x2"
        case .list: return "list.bullet"
        }
    }
}

/// Search and status filtering for scenes, preserving persistent `orderIndex` order.
struct SceneListFilter {
    var searchText: String = ""
    var projectID: UUID?
    var status: SceneStatus?

    var isFilteringActive: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || status != nil
    }

    func apply(to scenes: [StoryScene]) -> [StoryScene] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = scenes.filter { scene in
            if let projectID, scene.project?.id != projectID { return false }
            if let status, scene.status != status { return false }
            guard !query.isEmpty else { return true }

            if scene.title.localizedCaseInsensitiveContains(query)
                || scene.summary.localizedCaseInsensitiveContains(query)
                || scene.action.localizedCaseInsensitiveContains(query) {
                return true
            }
            if scene.location?.name.localizedCaseInsensitiveContains(query) == true {
                return true
            }
            if scene.characters.contains(where: { $0.name.localizedCaseInsensitiveContains(query) }) {
                return true
            }
            if scene.prompts.contains(where: { $0.text.localizedCaseInsensitiveContains(query) }) {
                return true
            }
            return false
        }

        return filtered.sorted { lhs, rhs in
            let lhsProject = lhs.project?.name ?? ""
            let rhsProject = rhs.project?.name ?? ""
            if lhsProject != rhsProject {
                return lhsProject.localizedStandardCompare(rhsProject) == .orderedAscending
            }
            if lhs.orderIndex != rhs.orderIndex {
                return lhs.orderIndex < rhs.orderIndex
            }
            return lhs.createdAt < rhs.createdAt
        }
    }
}

enum SceneDurationFormatter {
    static func format(_ seconds: Double) -> String {
        guard seconds > 0, seconds.isFinite else { return "—" }
        let rounded = (seconds * 10).rounded() / 10
        if rounded < 60 {
            if rounded.truncatingRemainder(dividingBy: 1) == 0 {
                return "\(Int(rounded))s"
            }
            return String(format: "%.1fs", rounded)
        }
        let totalSeconds = Int(rounded.rounded())
        let minutes = totalSeconds / 60
        let remainingSeconds = totalSeconds % 60
        return remainingSeconds == 0 ? "\(minutes)m" : "\(minutes)m \(remainingSeconds)s"
    }
}
