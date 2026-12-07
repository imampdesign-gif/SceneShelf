import Foundation
import SwiftData

/// Creates the SwiftData container that backs the local SceneShelf library.
enum AppModelContainer {
    enum ContainerError: LocalizedError {
        case cannotCreateLibraryFolder(underlying: Error)

        var errorDescription: String? {
            switch self {
            case .cannotCreateLibraryFolder(let underlying):
                return "SceneShelf couldn't create its library folder. \(underlying.localizedDescription)"
            }
        }
    }

    static let storeFileName = "SceneShelf.store"

    static var schema: Schema {
        Schema(versionedSchema: SceneShelfSchemaV1.self)
    }

    /// `~/Library/Containers/app.sceneshelf.SceneShelf/Data/Library/Application Support/SceneShelf`
    /// when sandboxed.
    static var libraryDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "SceneShelf", directoryHint: .isDirectory)
    }

    static var defaultStoreURL: URL {
        libraryDirectory.appending(path: storeFileName, directoryHint: .notDirectory)
    }

    /// True while the app is hosting unit tests; the on-disk library is left untouched then.
    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Creates the container used by the running app.
    static func makeDefault() throws -> ModelContainer {
        if isRunningTests {
            return try makeInMemory()
        }
        return try make(storeURL: defaultStoreURL)
    }

    /// Creates a persistent container at the given store URL.
    static func make(storeURL: URL) throws -> ModelContainer {
        let directory = storeURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw ContainerError.cannotCreateLibraryFolder(underlying: error)
        }
        let configuration = ModelConfiguration(
            schema: schema,
            url: storeURL,
            cloudKitDatabase: .none
        )
        return try ModelContainer(
            for: schema,
            migrationPlan: SceneShelfMigrationPlan.self,
            configurations: [configuration]
        )
    }

    /// Creates a throwaway in-memory container (tests and previews).
    static func makeInMemory() throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return try ModelContainer(
            for: schema,
            migrationPlan: SceneShelfMigrationPlan.self,
            configurations: [configuration]
        )
    }
}
