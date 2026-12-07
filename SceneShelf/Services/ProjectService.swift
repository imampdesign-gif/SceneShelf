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
    func createProject(
        name: String,
        summary: String = "",
        status: ProjectStatus = .planning,
        coverBookmarkData: Data? = nil
    ) throws -> Project {
        let trimmedName = try validatedName(name)
        let project = Project(
            name: trimmedName,
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            status: status
        )
        project.coverBookmarkData = coverBookmarkData
        context.insert(project)
        do {
            try context.save()
        } catch {
            context.delete(project)
            throw error
        }
        return project
    }

    /// Updates a project's editable metadata and saves it to the local store.
    func updateProject(
        _ project: Project,
        name: String,
        summary: String,
        status: ProjectStatus,
        coverBookmarkData: Data?
    ) throws {
        let trimmedName = try validatedName(name)
        let trimmedSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)

        let previousName = project.name
        let previousSummary = project.summary
        let previousStatusRaw = project.statusRaw
        let previousBookmark = project.coverBookmarkData
        let previousModifiedAt = project.modifiedAt

        project.name = trimmedName
        project.summary = trimmedSummary
        project.status = status
        project.coverBookmarkData = coverBookmarkData
        project.touch()

        do {
            try context.save()
        } catch {
            project.name = previousName
            project.summary = previousSummary
            project.statusRaw = previousStatusRaw
            project.coverBookmarkData = previousBookmark
            project.modifiedAt = previousModifiedAt
            throw error
        }
    }

    /// Updates only the project's status.
    func updateStatus(_ project: Project, to status: ProjectStatus) throws {
        guard project.status != status else { return }
        let previousStatusRaw = project.statusRaw
        let previousModifiedAt = project.modifiedAt

        project.status = status
        project.touch()

        do {
            try context.save()
        } catch {
            project.statusRaw = previousStatusRaw
            project.modifiedAt = previousModifiedAt
            throw error
        }
    }

    /// Replaces or clears the security-scoped bookmark for the project's cover image.
    func setCoverBookmark(_ project: Project, data: Data?) throws {
        let previousBookmark = project.coverBookmarkData
        let previousModifiedAt = project.modifiedAt

        project.coverBookmarkData = data
        project.touch()

        do {
            try context.save()
        } catch {
            project.coverBookmarkData = previousBookmark
            project.modifiedAt = previousModifiedAt
            throw error
        }
    }

    /// Refreshes a stale cover bookmark without altering the user-facing modification date.
    func refreshCoverBookmark(_ project: Project, data: Data) throws {
        project.coverBookmarkData = data
        try context.save()
    }

    /// Deletes the project and its owned SwiftData records. Original media files on disk are never touched.
    func deleteProject(_ project: Project) throws {
        context.delete(project)
        try context.save()
    }

    private func validatedName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ProjectValidationError.emptyName
        }
        return trimmed
    }
}
