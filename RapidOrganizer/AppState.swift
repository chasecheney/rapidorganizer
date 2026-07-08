import SwiftUI

@MainActor
final class AppState: ObservableObject {

    @Published var zones: [DropZone] = [] { didSet { persistZones() } }
    @Published var separators: [ZoneSeparator] = [] { didSet { persistSeparators() } }
    @Published var statusMessage: String = ""

    private var statusClearTask: Task<Void, Never>?
    private static let zoneBookmarksKey = "RapidOrganizer.zoneBookmarks"
    private static let legacyZonesKey = "RapidOrganizer.zonePaths"
    private static let separatorsKey = "RapidOrganizer.separatorGaps"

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
        guard let index = zones.firstIndex(where: { $0.id == zone.id }) else { return }
        // Balance the startAccessing... call made when the zone was restored
        // from a security-scoped bookmark (harmless no-op otherwise).
        zone.folderURL.stopAccessingSecurityScopedResource()
        zones.remove(at: index)
        // Shift separators past the removed zone; drop any that no longer
        // sit between two zones (or would collide after shifting).
        var occupiedGaps = Set<Int>()
        separators = separators.compactMap { separator in
            var separator = separator
            if separator.gap > index { separator.gap -= 1 }
            guard isValidGap(separator.gap), !occupiedGaps.contains(separator.gap) else { return nil }
            occupiedGaps.insert(separator.gap)
            return separator
        }
    }

    /// Moves a zone so it ends up at `insertionIndex` (a position in the
    /// current list, 0...count). Separators keep their gap positions.
    func moveZone(_ id: UUID, toInsertionIndex insertionIndex: Int) {
        guard let from = zones.firstIndex(where: { $0.id == id }) else { return }
        var to = insertionIndex
        if to > from { to -= 1 }
        guard to != from, to >= 0, to < zones.count else { return }
        let zone = zones.remove(at: from)
        zones.insert(zone, at: to)
    }

    /// Swaps a zone with its neighbor (offset -1 = up, +1 = down).
    func nudgeZone(_ id: UUID, by offset: Int) {
        guard let from = zones.firstIndex(where: { $0.id == id }) else { return }
        let to = from + offset
        guard to >= 0, to < zones.count else { return }
        zones.swapAt(from, to)
    }

    // MARK: - Separators

    func separator(atGap gap: Int) -> ZoneSeparator? {
        separators.first { $0.gap == gap }
    }

    func addSeparator(atGap gap: Int) {
        guard isValidGap(gap), separator(atGap: gap) == nil else { return }
        separators.append(ZoneSeparator(id: UUID(), gap: gap))
    }

    func moveSeparator(_ id: UUID, toGap gap: Int) {
        guard isValidGap(gap),
              let index = separators.firstIndex(where: { $0.id == id }),
              separator(atGap: gap) == nil || separator(atGap: gap)?.id == id
        else { return }
        separators[index].gap = gap
    }

    func removeSeparator(_ id: UUID) {
        separators.removeAll { $0.id == id }
    }

    private func isValidGap(_ gap: Int) -> Bool {
        gap >= 1 && gap < zones.count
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

    /// Zones persist as security-scoped bookmarks: with App Sandbox on,
    /// a raw path would be unreadable after relaunch — the bookmark carries
    /// the user's original drag-in consent across launches.
    private func persistZones() {
        let bookmarks = zones.compactMap { zone in
            try? zone.folderURL.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        }
        UserDefaults.standard.set(bookmarks, forKey: Self.zoneBookmarksKey)
    }

    private func persistSeparators() {
        UserDefaults.standard.set(separators.map(\.gap), forKey: Self.separatorsKey)
    }

    private func restore() {
        let defaults = UserDefaults.standard
        if let bookmarks = defaults.array(forKey: Self.zoneBookmarksKey) as? [Data] {
            zones = bookmarks.compactMap { data in
                var isStale = false
                guard let url = try? URL(
                    resolvingBookmarkData: data,
                    options: .withSecurityScope,
                    relativeTo: nil,
                    bookmarkDataIsStale: &isStale
                ) else { return nil }
                guard url.startAccessingSecurityScopedResource(),
                      FileOperations.isDirectory(url) else { return nil }
                return DropZone(folderURL: url)
            }
            if zones.count != bookmarks.count {
                // Some folders are gone or inaccessible; rewrite storage.
                persistZones()
            }
        } else if let paths = defaults.stringArray(forKey: Self.legacyZonesKey) {
            // Pre-sandbox versions stored raw paths. Best effort: folders may
            // not be accessible under the sandbox until dragged in again.
            zones = paths
                .map { URL(fileURLWithPath: $0) }
                .filter { FileOperations.isDirectory($0) }
                .map { DropZone(folderURL: $0) }
            defaults.removeObject(forKey: Self.legacyZonesKey)
        }
        if let gaps = defaults.array(forKey: Self.separatorsKey) as? [Int] {
            separators = Array(Set(gaps))
                .sorted()
                .filter { isValidGap($0) }
                .map { ZoneSeparator(id: UUID(), gap: $0) }
        }
    }
}
