import Foundation

enum ProjectSortOrder: String, CaseIterable, Identifiable {
    case lastModified
    case name
    case created

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lastModified: return "Last Modified"
        case .name: return "Name"
        case .created: return "Date Created"
        }
    }
}

/// Search, status filter and sort applied to the project list.
struct ProjectListFilter {
    var searchText: String = ""
    var status: ProjectStatus?
    var sortOrder: ProjectSortOrder = .lastModified

    func apply(to projects: [Project]) -> [Project] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = projects.filter { project in
            if let status, project.status != status { return false }
            guard !query.isEmpty else { return true }
            return project.name.localizedCaseInsensitiveContains(query)
                || project.summary.localizedCaseInsensitiveContains(query)
        }
        switch sortOrder {
        case .lastModified:
            return filtered.sorted { $0.modifiedAt > $1.modifiedAt }
        case .created:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        case .name:
            return filtered.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
    }
}
