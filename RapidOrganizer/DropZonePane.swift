import SwiftUI
import UniformTypeIdentifiers

/// Collects frames (in the "pane" coordinate space) of the drop zones
/// (keyed by index) and the separator palette (keyed by `paletteFrameKey`).
private struct PaneFramesKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

private let paletteFrameKey = -1

/// Live state while a separator bar is being dragged.
private struct SeparatorDrag {
    var existingID: UUID?   // nil = dragging a new separator from the palette
    var location: CGPoint
    var targetGap: Int?
}

/// The floating window's content: stack of drop zones, an "add zone" target,
/// a separator palette, and a fixed status strip.
/// Zones share the available height equally, but never shrink below 50 pt;
/// once they hit the minimum the stack scrolls.
struct DropZonePane: View {
    @EnvironmentObject private var appState: AppState

    private let spacing: CGFloat = 6
    private let addTargetHeight: CGFloat = 56
    private let minZoneHeight: CGFloat = 50
    private let statusHeight: CGFloat = 16
    private let separatorHeight: CGFloat = 10
    private let paletteHeight: CGFloat = 16

    @State private var frames: [Int: CGRect] = [:]
    @State private var drag: SeparatorDrag?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                VStack(spacing: spacing) {
                    if appState.zones.isEmpty {
                        AddZoneTarget()
                            .frame(maxHeight: .infinity)
                    } else {
                        zoneStack(totalHeight: geo.size.height)
                        AddZoneTarget()
                            .frame(height: addTargetHeight)
                    }

                    separatorPalette

                    // Always reserved, so zones never resize when a message
                    // appears or disappears.
                    Text(appState.statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(height: statusHeight)
                }
                .padding(6)

                dragOverlay(paneSize: geo.size)
            }
            .coordinateSpace(name: "pane")
        }
        .onPreferenceChange(PaneFramesKey.self) { frames = $0 }
        .frame(minWidth: 100)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Zones + separators

    private func zoneStack(totalHeight: CGFloat) -> some View {
        let count = appState.zones.count
        let separatorCount = appState.separators.count
        let innerGaps = CGFloat(max(count + separatorCount - 1, 0))
        let available = totalHeight
            - 12                        // outer padding
            - spacing * 3               // gaps around add target, palette, status
            - addTargetHeight
            - paletteHeight
            - statusHeight
            - innerGaps * spacing
            - CGFloat(separatorCount) * separatorHeight
        let zoneHeight = max(minZoneHeight, available / CGFloat(count))

        return ScrollView(showsIndicators: false) {
            VStack(spacing: spacing) {
                ForEach(Array(appState.zones.enumerated()), id: \.element.id) { index, zone in
                    if index > 0, let separator = appState.separator(atGap: index) {
                        placedSeparator(separator)
                    }
                    DropZoneView(zone: zone)
                        .frame(height: zoneHeight)
                        .background(GeometryReader { g in
                            Color.clear.preference(
                                key: PaneFramesKey.self,
                                value: [index: g.frame(in: .named("pane"))]
                            )
                        })
                }
            }
        }
    }

    private func placedSeparator(_ separator: ZoneSeparator) -> some View {
        SeparatorBar(prominent: drag?.existingID == separator.id)
            .frame(height: separatorHeight)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .gesture(separatorDragGesture(existingID: separator.id))
            .contextMenu {
                Button("Remove Separator") { appState.removeSeparator(separator.id) }
            }
            .help("Drag to move. Drag down to the bottom bar or right-click to remove.")
    }

    // MARK: - Palette (bottom bar)

    private var separatorPalette: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.secondary.opacity(0.08))
            SeparatorBar(prominent: false, width: 36)
        }
        .frame(height: paletteHeight)
        .contentShape(Rectangle())
        .gesture(separatorDragGesture(existingID: nil))
        .help("Drag up between two zones to add a separator")
        .background(GeometryReader { g in
            Color.clear.preference(
                key: PaneFramesKey.self,
                value: [paletteFrameKey: g.frame(in: .named("pane"))]
            )
        })
    }

    // MARK: - Dragging

    private func separatorDragGesture(existingID: UUID?) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("pane"))
            .onChanged { value in
                drag = SeparatorDrag(
                    existingID: existingID,
                    location: value.location,
                    targetGap: nearestGap(to: value.location.y)
                )
            }
            .onEnded { value in
                defer { drag = nil }
                let gap = nearestGap(to: value.location.y)
                if let id = existingID {
                    if isInRemoveArea(value.location) {
                        appState.removeSeparator(id)
                    } else if let gap {
                        appState.moveSeparator(id, toGap: gap)
                    }
                } else if let gap {
                    appState.addSeparator(atGap: gap)
                }
            }
    }

    /// The gap boundary (between two adjacent zones) closest to `y`,
    /// within a 40 pt snap distance.
    private func nearestGap(to y: CGFloat) -> Int? {
        var best: (gap: Int, distance: CGFloat)?
        for gap in 1..<max(appState.zones.count, 1) {
            guard let boundary = boundaryY(for: gap) else { continue }
            let distance = abs(y - boundary)
            if distance < (best?.distance ?? .infinity) {
                best = (gap, distance)
            }
        }
        guard let best, best.distance <= 40 else { return nil }
        return best.gap
    }

    /// Vertical midpoint of the gap above `zones[gap]`, in pane coordinates.
    private func boundaryY(for gap: Int) -> CGFloat? {
        guard let above = frames[gap - 1], let below = frames[gap] else { return nil }
        return (above.maxY + below.minY) / 2
    }

    /// The palette region doubles as the "remove" target while dragging.
    private func isInRemoveArea(_ point: CGPoint) -> Bool {
        guard let palette = frames[paletteFrameKey] else { return false }
        return point.y >= palette.minY - 6
    }

    @ViewBuilder
    private func dragOverlay(paneSize: CGSize) -> some View {
        if let drag {
            // Highlight the gap the separator would snap to.
            if !isInRemoveArea(drag.location) || drag.existingID == nil,
               let gap = drag.targetGap,
               let y = boundaryY(for: gap) {
                Capsule()
                    .fill(Color.accentColor.opacity(0.8))
                    .frame(width: paneSize.width - 24, height: 3)
                    .position(x: paneSize.width / 2, y: y)
                    .allowsHitTesting(false)
            }

            // Tint the palette red when a drop there would remove the separator.
            if drag.existingID != nil, isInRemoveArea(drag.location),
               let palette = frames[paletteFrameKey] {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.red.opacity(0.18))
                    .frame(width: palette.width, height: palette.height)
                    .position(x: palette.midX, y: palette.midY)
                    .allowsHitTesting(false)
            }

            // The bar itself, following the pointer.
            Capsule()
                .fill(Color.accentColor)
                .frame(width: 60, height: 4)
                .position(drag.location)
                .allowsHitTesting(false)
        }
    }
}

/// The visual for a separator: a slim capsule line.
struct SeparatorBar: View {
    var prominent: Bool
    var width: CGFloat? = nil

    var body: some View {
        Capsule()
            .fill(prominent ? Color.accentColor : Color.secondary.opacity(0.55))
            .frame(width: width, height: 3)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .padding(.horizontal, width == nil ? 12 : 0)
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
