import Foundation
import SwiftData

enum LocationValidationError: LocalizedError, Equatable {
    case emptyName

    var errorDescription: String? {
        switch self {
        case .emptyName:
            return "A location needs a name."
        }
    }
}

/// Persistence operations for `StoryLocation`.
struct LocationService {
    let context: ModelContext

    @discardableResult
    func createLocation(
        in project: Project,
        name: String,
        summary: String = "",
        environment: String = "",
        lighting: String = "",
        referenceAssets: [Asset] = []
    ) throws -> StoryLocation {
        let trimmedName = try validatedName(name)
        let location = StoryLocation(
            name: trimmedName,
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            environment: environment.trimmingCharacters(in: .whitespacesAndNewlines),
            lighting: lighting.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        context.insert(location)
        project.locations.append(location)
        for asset in referenceAssets where !location.referenceAssets.contains(where: { $0.id == asset.id }) {
            location.referenceAssets.append(asset)
        }
        project.touch()

        do {
            try context.save()
        } catch {
            context.delete(location)
            throw error
        }
        return location
    }

    func updateLocation(
        _ location: StoryLocation,
        name: String,
        summary: String,
        environment: String,
        lighting: String
    ) throws {
        let trimmedName = try validatedName(name)

        let prevName = location.name
        let prevSummary = location.summary
        let prevEnvironment = location.environment
        let prevLighting = location.lighting
        let prevModified = location.modifiedAt

        location.name = trimmedName
        location.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        location.environment = environment.trimmingCharacters(in: .whitespacesAndNewlines)
        location.lighting = lighting.trimmingCharacters(in: .whitespacesAndNewlines)
        location.modifiedAt = Date()
        location.project?.touch()

        do {
            try context.save()
        } catch {
            location.name = prevName
            location.summary = prevSummary
            location.environment = prevEnvironment
            location.lighting = prevLighting
            location.modifiedAt = prevModified
            throw error
        }
    }

    func attachReferenceAssets(_ assets: [Asset], to location: StoryLocation) throws {
        var didChange = false
        let projectID = location.project?.id
        for asset in assets where asset.project?.id == projectID && asset.kind == .image {
            if !location.referenceAssets.contains(where: { $0.id == asset.id }) {
                location.referenceAssets.append(asset)
                didChange = true
            }
        }
        guard didChange else { return }
        location.modifiedAt = Date()
        location.project?.touch()
        try context.save()
    }

    func detachReferenceAsset(_ asset: Asset, from location: StoryLocation) throws {
        location.referenceAssets.removeAll { $0.id == asset.id }
        location.modifiedAt = Date()
        location.project?.touch()
        try context.save()
    }

    /// Deletes the location record. Linked scenes and reference assets remain intact.
    func deleteLocation(_ location: StoryLocation) throws {
        let project = location.project
        context.delete(location)
        project?.touch()
        try context.save()
    }

    private func validatedName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw LocationValidationError.emptyName
        }
        return trimmed
    }
}
