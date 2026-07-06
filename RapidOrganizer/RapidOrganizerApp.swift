import SwiftUI

@main
struct RapidOrganizerApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        Window("Rapid Organizer", id: "main") {
            ContentView()
                .environmentObject(appState)
        }
        .defaultSize(width: 240, height: 460)
        .windowResizability(.contentMinSize)
    }
}
