import Foundation

/// Aggregate counts shown on the dashboard.
struct LibrarySummary: Equatable {
    var projectCount: Int
    var sceneCount: Int
    var characterCount: Int
    var assetCount: Int

    init(projectCount: Int = 0, sceneCount: Int = 0, characterCount: Int = 0, assetCount: Int = 0) {
        self.projectCount = projectCount
        self.sceneCount = sceneCount
        self.characterCount = characterCount
        self.assetCount = assetCount
    }

    init(projects: [Project]) {
        self.init(
            projectCount: projects.count,
            sceneCount: projects.reduce(0) { $0 + $1.scenes.count },
            characterCount: projects.reduce(0) { $0 + $1.characters.count },
            assetCount: projects.reduce(0) { $0 + $1.assets.count }
        )
    }
}

/// Time-of-day greeting for the dashboard header.
enum Greeting {
    static func text(for date: Date, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Welcome back"
        }
    }
}
