import Foundation

enum AssetSortOrder: String, CaseIterable, Identifiable {
    case newest
    case name
    case size
    case kind

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newest: return "Date Added"
        case .name: return "Name"
        case .size: return "File Size"
        case .kind: return "Type"
        }
    }
}

enum AssetAvailabilityFilter: String, CaseIterable, Identifiable {
    case all
    case available
    case missing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All Files"
        case .available: return "Available"
        case .missing: return "Missing"
        }
    }
}

/// Search, project/kind/availability filtering and sorting for the Asset Manager.
struct AssetListFilter {
    var searchText: String = ""
    var projectID: UUID?
    var kind: AssetKind?
    var availability: AssetAvailabilityFilter = .all
    var sortOrder: AssetSortOrder = .newest

    func apply(to assets: [Asset]) -> [Asset] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = assets.filter { asset in
            if let projectID, asset.project?.id != projectID { return false }
            if let kind, asset.kind != kind { return false }
            switch availability {
            case .all: break
            case .available: if asset.isMissing { return false }
            case .missing: if !asset.isMissing { return false }
            }
            guard !query.isEmpty else { return true }

            if asset.fileName.localizedCaseInsensitiveContains(query)
                || asset.fileExtension.localizedCaseInsensitiveContains(query)
                || asset.lastKnownPath.localizedCaseInsensitiveContains(query) {
                return true
            }
            if asset.referencedByScenes.contains(where: { $0.title.localizedCaseInsensitiveContains(query) })
                || asset.generatedForScenes.contains(where: { $0.title.localizedCaseInsensitiveContains(query) })
                || asset.referencedByCharacters.contains(where: { $0.name.localizedCaseInsensitiveContains(query) })
                || asset.referencedByLocations.contains(where: { $0.name.localizedCaseInsensitiveContains(query) }) {
                return true
            }
            return false
        }

        switch sortOrder {
        case .newest:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        case .name:
            return filtered.sorted { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
        case .size:
            return filtered.sorted { $0.fileSize > $1.fileSize }
        case .kind:
            return filtered.sorted {
                if $0.kindRaw != $1.kindRaw {
                    return $0.kind.title.localizedStandardCompare($1.kind.title) == .orderedAscending
                }
                return $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending
            }
        }
    }
}
