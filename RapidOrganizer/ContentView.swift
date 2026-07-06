import SwiftUI
import QuickLook

struct ContentView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        HSplitView {
            DropZonePane()
                .frame(minWidth: 100, idealWidth: 230, maxWidth: 600, maxHeight: .infinity)
            FileBrowserPane()
                .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Rapid Organizer")
        // Hidden button so Space triggers Quick Look from anywhere in the window.
        .background(
            Button("") { appState.togglePreview() }
                .keyboardShortcut(.space, modifiers: [])
                .opacity(0)
                .frame(width: 0, height: 0)
        )
        .quickLookPreview($appState.previewURL)
    }
}
