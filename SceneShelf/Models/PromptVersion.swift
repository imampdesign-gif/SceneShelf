import Foundation
import SwiftData

/// An immutable snapshot of a prompt's text at a point in time.
@Model
final class PromptVersion {
    var id: UUID = UUID()
    var versionNumber: Int = 1
    var text: String = ""
    var createdAt: Date = Date()

    var prompt: Prompt?

    init(versionNumber: Int, text: String) {
        self.id = UUID()
        self.versionNumber = versionNumber
        self.text = text
        self.createdAt = Date()
    }
}
