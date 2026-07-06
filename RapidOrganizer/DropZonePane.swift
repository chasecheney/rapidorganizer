import SwiftUI
import UniformTypeIdentifiers

/// Left pane: stack of drop zones plus an "add zone" target.
/// Zones share the available height equally, but never shrink below 50 pt;
/// once they hit the minimum the stack scrolls.
struct DropZonePane: View {
    @EnvironmentObject private var appState: AppState

    private let spacing: CGFloat = 6
    private let addTargetHeight: CGFloat = 56
    private let minZoneHeight: CGFloat = 50

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: spacing) {
                if appState.zones.isEmpty {
                    AddZoneTarget()
                        .frame(maxHeight: .infinity)
                } else {
                    let count = CGFloat(appState.zones.count)
                    let statusHeight: CGFloat = appState.statusMessage.isEmpty ? 0 : 22
                    let available = geo.size.height
                        - addTargetHeight
                        - statusHeight
                        - spacing * (count + 1)
                        - 12 // outer padding
                    let zoneHeight = max(minZoneHeight, available / count)

                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: spacing) {
                            ForEach(appState.zones) { zone in
                                DropZoneView(zone: zone)
                                    .frame(height: zoneHeight)
                            }
                        }
                    }

                    AddZoneTarget()
                        .frame(height: addTargetHeight)
                }

                if !appState.statusMessage.isEmpty {
                    Text(appState.statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(height: 16)
                }
            }
            .padding(6)
        }
        .frame(minWidth: 100)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// A single zone. Drop files/folders to move them into the zone's folder
/// (hold Option to copy). Right-click to remove the zone.
struct DropZoneView: View {
    let zone: DropZone
    @EnvironmentObject private var appState: AppState
    @State private var isTargeted = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(isTargeted ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12))
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isTargeted ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: isTargeted ? 2 : 1)

            VStack(spacing: 2) {
                Image(systemName: "folder.fill")
                    .font(.title3)
                    .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary)
                Text(zone.name)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text(zone.path)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 8)
        }
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            // Option held at drop time = copy instead of move (Finder behavior).
            let copy = NSEvent.modifierFlags.contains(.option)
            FileOperations.loadURLs(from: providers) { urls in
                appState.transfer(urls: urls, to: zone, copy: copy)
            }
            return true
        }
        .contextMenu {
            Button("Remove Zone") { appState.removeZone(zone) }
            Divider()
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([zone.folderURL])
            }
        }
        .help("Drop files to move here. Hold ⌥ to copy. Right-click to remove.")
    }
}

/// Dashed target that turns a dropped folder into a new zone.
struct AddZoneTarget: View {
    @EnvironmentObject private var appState: AppState
    @State private var isTargeted = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(isTargeted ? Color.accentColor.opacity(0.15) : Color.clear)
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(
                    isTargeted ? Color.accentColor : Color.secondary.opacity(0.4),
                    style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
                )
            VStack(spacing: 3) {
                Image(systemName: "plus.circle")
                    .foregroundStyle(.secondary)
                Text("Drop folder to add zone")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(4)
        }
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            FileOperations.loadURLs(from: providers) { urls in
                appState.addZones(from: urls)
            }
            return true
        }
    }
}
