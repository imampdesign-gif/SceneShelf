import Foundation

enum PromptSortOrder: String, CaseIterable, Identifiable {
    case lastModified
    case title
    case created

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lastModified: return "Last Modified"
        case .title: return "Title"
        case .created: return "Date Created"
        }
    }
}

/// Search, project/scene/type filter and sort for the Prompt Manager.
struct PromptListFilter {
    var searchText: String = ""
    var projectID: UUID?
    var sceneID: UUID?
    var type: PromptType?
    var sortOrder: PromptSortOrder = .lastModified

    func apply(to prompts: [Prompt]) -> [Prompt] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = prompts.filter { prompt in
            if let projectID, prompt.project?.id != projectID { return false }
            if let sceneID, prompt.scene?.id != sceneID { return false }
            if let type, prompt.type != type { return false }
            guard !query.isEmpty else { return true }

            return prompt.title.localizedCaseInsensitiveContains(query)
                || prompt.text.localizedCaseInsensitiveContains(query)
                || (prompt.scene?.title.localizedCaseInsensitiveContains(query) ?? false)
                || (prompt.project?.name.localizedCaseInsensitiveContains(query) ?? false)
        }

        switch sortOrder {
        case .lastModified:
            return filtered.sorted { $0.modifiedAt > $1.modifiedAt }
        case .created:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        case .title:
            return filtered.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
    }
}

enum PromptStats {
    static func characterCount(for text: String) -> Int {
        text.count
    }

    static func wordCount(for text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }
}
