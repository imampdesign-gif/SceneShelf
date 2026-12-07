import SwiftUI
import AppKit

/// Shown instead of the main window if the local library can't be opened.
struct StoreErrorView: View {
    let error: Error

    var body: some View {
        ContentUnavailableView {
            Label("Library Unavailable", systemImage: "exclamationmark.triangle")
        } description: {
            Text("SceneShelf couldn't open its local library. Your media files were not touched.\n\n\(error.localizedDescription)")
        } actions: {
            Button("Show Library Folder") {
                NSWorkspace.shared.activateFileViewerSelecting([AppModelContainer.libraryDirectory])
            }
            Button("Quit SceneShelf") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(minWidth: 600, minHeight: 400)
    }
}
