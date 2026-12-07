import Foundation
import SwiftData

enum ProjectValidationError: LocalizedError, Equatable {
    case emptyName

    var errorDescription: String? {
        switch self {
        case .emptyName:
            return "A project needs a name."
        }
    }
}

/// Project persistence operations, kept out of SwiftUI views.
struct ProjectService {
    let context: ModelContext

    /// Creates and saves a project. Whitespace around the name and summary is trimmed.
    @discardableResult
    func createProject(name: String, summary: String = "", status: ProjectStatus = .planning) throws -> Project {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw ProjectValidationError.emptyName
        }
        let project = Project(
            name: trimmedName,
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            status: status
        )
        context.insert(project)
        do {
            try context.save()
        } catch {
            context.delete(project)
            throw error
        }
        return project
    }
}
