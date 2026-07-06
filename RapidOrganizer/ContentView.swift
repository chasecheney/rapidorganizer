import SwiftUI
import AppKit

struct ContentView: View {
    var body: some View {
        DropZonePane()
            .frame(minWidth: 120, minHeight: 160)
            .background(FloatingWindowConfigurator())
            .navigationTitle("Rapid Organizer")
    }
}

/// Turns the hosting window into a persistent floating panel:
/// stays above other windows (including Finder), follows you across
/// Spaces, and remembers its position and size between launches.
private struct FloatingWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.isReleasedWhenClosed = false
            window.setFrameAutosaveName("RapidOrganizerFloatingWindow")
            // A drop target shouldn't steal focus from the app you're dragging from.
            window.hidesOnDeactivate = false
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
