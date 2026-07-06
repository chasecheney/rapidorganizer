import SwiftUI

@MainActor
final class AppState: ObservableObject {

    @Published var zones: [DropZone] = [] { didSet { persistZones() } }
    @Published var statusMessage: String = ""

    private var statusClearTask: Task<Void, Never>?
    private static let zonesKey = "RapidOrganizer.zonePaths"

    init() {
        restore()
    }

    // MARK: - Zones

    func addZones(from urls: [URL]) {
        let folders = urls.filter { FileOperations.isDirectory($0) }
        for url in folders where !zones.contains(where: { $0.folderURL == url }) {
            zones.append(DropZone(folderURL: url))
        }
        if folders.isEmpty && !urls.isEmpty {
            showStatus("Only folders can become drop zones")
        }
    }

    func removeZone(_ zone: DropZone) {
        zones.removeAll { $0.id == zone.id }
    }

    /// Moves (or copies) dropped URLs into the zone's folder.
    func transfer(urls: [URL], to zone: DropZone, copy: Bool) {
        guard !urls.isEmpty else { return }
        let transferred = FileOperations.transfer(urls, to: zone.folderURL, copy: copy)
        let verb = copy ? "Copied" : "Moved"
        let noun = transferred.count == 1 ? "item" : "items"
        showStatus(transferred.isEmpty
                   ? "Nothing to \(copy ? "copy" : "move")"
                   : "\(verb) \(transferred.count) \(noun) to \(zone.name)")
    }

    // MARK: - Status

    func showStatus(_ message: String) {
        statusMessage = message
        statusClearTask?.cancel()
        statusClearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled {
                self?.statusMessage = ""
            }
        }
    }

    // MARK: - Persistence

    private func persistZones() {
        UserDefaults.standard.set(zones.map(\.path), forKey: Self.zonesKey)
    }

    private func restore() {
        if let paths = UserDefaults.standard.stringArray(forKey: Self.zonesKey) {
            zones = paths
                .map { URL(fileURLWithPath: $0) }
                .filter { FileOperations.isDirectory($0) }
                .map { DropZone(folderURL: $0) }
        }
    }
}
