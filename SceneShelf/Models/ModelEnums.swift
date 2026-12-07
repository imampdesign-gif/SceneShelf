import Foundation

/// Lifecycle status of a production project.
enum ProjectStatus: String, CaseIterable, Identifiable, Codable, Sendable {
    case planning
    case inProgress
    case completed
    case archived

    var id: String { rawValue }

    var title: String {
        switch self {
        case .planning: return "Planning"
        case .inProgress: return "In Progress"
        case .completed: return "Completed"
        case .archived: return "Archived"
        }
    }

    var symbolName: String {
        switch self {
        case .planning: return "pencil.and.outline"
        case .inProgress: return "play.circle"
        case .completed: return "checkmark.circle"
        case .archived: return "archivebox"
        }
    }
}

/// Production status of a single scene.
enum SceneStatus: String, CaseIterable, Identifiable, Codable, Sendable {
    case draft
    case ready
    case generated
    case approved

    var id: String { rawValue }

    var title: String {
        switch self {
        case .draft: return "Draft"
        case .ready: return "Ready"
        case .generated: return "Generated"
        case .approved: return "Approved"
        }
    }

    var symbolName: String {
        switch self {
        case .draft: return "doc.text"
        case .ready: return "checkmark.circle"
        case .generated: return "sparkles"
        case .approved: return "checkmark.seal.fill"
        }
    }
}

/// The kind of text a prompt holds.
enum PromptType: String, CaseIterable, Identifiable, Codable, Sendable {
    case image
    case video
    case negative
    case voiceover

    var id: String { rawValue }

    var title: String {
        switch self {
        case .image: return "Image Prompt"
        case .video: return "Video Prompt"
        case .negative: return "Negative Prompt"
        case .voiceover: return "Voiceover"
        }
    }

    var symbolName: String {
        switch self {
        case .image: return "photo"
        case .video: return "video"
        case .negative: return "minus.circle"
        case .voiceover: return "waveform"
        }
    }
}

/// Media category of a referenced file.
enum AssetKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case image
    case video
    case audio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .image: return "Image"
        case .video: return "Video"
        case .audio: return "Audio"
        }
    }

    var symbolName: String {
        switch self {
        case .image: return "photo"
        case .video: return "film"
        case .audio: return "waveform"
        }
    }
}
