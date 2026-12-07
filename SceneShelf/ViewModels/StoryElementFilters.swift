import Foundation

enum LibrarySortOrder: String, CaseIterable, Identifiable {
    case name
    case lastModified
    case created

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: return "Name"
        case .lastModified: return "Last Modified"
        case .created: return "Date Created"
        }
    }
}

/// Search, project filter and sort for characters.
struct CharacterListFilter {
    var searchText: String = ""
    var projectID: UUID?
    var sortOrder: LibrarySortOrder = .name

    func apply(to characters: [StoryCharacter]) -> [StoryCharacter] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = characters.filter { character in
            if let projectID, character.project?.id != projectID { return false }
            guard !query.isEmpty else { return true }
            return character.name.localizedCaseInsensitiveContains(query)
                || character.appearance.localizedCaseInsensitiveContains(query)
                || character.clothing.localizedCaseInsensitiveContains(query)
                || character.notes.localizedCaseInsensitiveContains(query)
        }
        switch sortOrder {
        case .name:
            return filtered.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .lastModified:
            return filtered.sorted { $0.modifiedAt > $1.modifiedAt }
        case .created:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        }
    }
}

/// Search, project filter and sort for locations.
struct LocationListFilter {
    var searchText: String = ""
    var projectID: UUID?
    var sortOrder: LibrarySortOrder = .name

    func apply(to locations: [StoryLocation]) -> [StoryLocation] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = locations.filter { location in
            if let projectID, location.project?.id != projectID { return false }
            guard !query.isEmpty else { return true }
            return location.name.localizedCaseInsensitiveContains(query)
                || location.summary.localizedCaseInsensitiveContains(query)
                || location.environment.localizedCaseInsensitiveContains(query)
                || location.lighting.localizedCaseInsensitiveContains(query)
        }
        switch sortOrder {
        case .name:
            return filtered.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .lastModified:
            return filtered.sorted { $0.modifiedAt > $1.modifiedAt }
        case .created:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        }
    }
}
