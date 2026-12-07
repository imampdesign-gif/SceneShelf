import Foundation
import SwiftData

/// A reference to a media file that stays in its original location.
/// SceneShelf stores a security-scoped bookmark and metadata only — the
/// original file is never moved, renamed, modified or copied.
@Model
final class Asset {
    var id: UUID = UUID()
    var fileName: String = ""
    var fileExtension: String = ""
    var kindRaw: String = AssetKind.image.rawValue
    var fileSize: Int64 = 0
    /// Security-scoped bookmark used to regain access after relaunch.
    var bookmarkData: Data?
    /// Last known path, shown to the user when the file is missing.
    var lastKnownPath: String = ""
    var isMissing: Bool = false
    var lastVerifiedAt: Date?
    var createdAt: Date = Date()

    var project: Project?

    /// Inverse declared on `StoryScene.referenceAssets`.
    var referencedByScenes: [StoryScene] = []
    /// Inverse declared on `StoryScene.generatedAssets`.
    var generatedForScenes: [StoryScene] = []
    /// Inverse declared on `StoryCharacter.referenceAssets`.
    var referencedByCharacters: [StoryCharacter] = []
    /// Inverse declared on `StoryLocation.referenceAssets`.
    var referencedByLocations: [StoryLocation] = []

    var kind: AssetKind {
        get { AssetKind(rawValue: kindRaw) ?? .image }
        set { kindRaw = newValue.rawValue }
    }

    init(fileName: String, fileExtension: String, kind: AssetKind, fileSize: Int64 = 0,
         bookmarkData: Data? = nil, lastKnownPath: String = "") {
        self.id = UUID()
        self.fileName = fileName
        self.fileExtension = fileExtension
        self.kindRaw = kind.rawValue
        self.fileSize = fileSize
        self.bookmarkData = bookmarkData
        self.lastKnownPath = lastKnownPath
        self.createdAt = Date()
    }
}
