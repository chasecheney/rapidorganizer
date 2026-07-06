import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AppState: ObservableObject {

    // MARK: - Drop zones (left pane)
    @Published var zones: [DropZone] = [] { didSet { persistZones() } }

    // MARK: - File browser (right pane)
    @Published var browsedFolder: URL? { didSet { persistBrowsedFolder() } }
    @Published var files: [FileItem] = []
    @Published var sortKey: SortKey = .name
    @Published var sortAscending: Bool = true
    @Published var viewMode: ViewMode = .list
    @Published var iconSize: Double = 64
    @Published var selection: Set<URL> = []
    @Published var previewURL: URL?
    @Published var statusMessage: String = ""

    private var folderMonitor: FolderMonitor?
    private var statusClearTask: Task<Void, Never>?

    private static let zonesKey = "RapidOrganizer.zonePaths"
    private static let folderKey = "RapidOrganizer.browsedFolderPath"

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
        refresh()
    }

    // MARK: - Browsing

    func browse(_ url: URL) {
        guard FileOperations.isDirectory(url) else { return }
        browsedFolder = url
        selection = []
        folderMonitor = FolderMonitor(url: url) { [weak self] in
            self?.refresh()
        }
        refresh()
    }

    func browseParent() {
        guard let current = browsedFolder else { return }
        let parent = current.deletingLastPathComponent()
        if parent.path != current.path {
            browse(parent)
        }
    }

    func refresh() {
        guard let folder = browsedFolder else {
            files = []
            return
        }
        let keys: [URLResourceKey] = [.isDirectoryKey, .contentModificationDateKey, .contentTypeKey, .fileSizeKey]
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        )) ?? []

        files = contents.map { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            let isDir = values?.isDirectory ?? false
            let type: String
            if isDir {
                type = "Folder"
            } else if let contentType = values?.contentType {
                type = contentType.localizedDescription ?? contentType.preferredFilenameExtension?.uppercased() ?? "Document"
            } else {
                type = url.pathExtension.isEmpty ? "Document" : url.pathExtension.uppercased()
            }
            return FileItem(
                url: url,
                name: url.lastPathComponent,
                isDirectory: isDir,
                dateModified: values?.contentModificationDate ?? .distantPast,
                typeDescription: type,
                size: Int64(values?.fileSize ?? 0)
            )
        }

        // Drop selections for files that no longer exist.
        let existing = Set(files.map(\.url))
        selection = selection.intersection(existing)
    }

    var sortedFiles: [FileItem] {
        let sorted: [FileItem]
        switch sortKey {
        case .name:
            sorted = files.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .date:
            sorted = files.sorted { $0.dateModified < $1.dateModified }
        case .type:
            sorted = files.sorted {
                if $0.typeDescription != $1.typeDescription {
                    return $0.typeDescription.localizedStandardCompare($1.typeDescription) == .orderedAscending
                }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
        return sortAscending ? sorted : sorted.reversed()
    }

    /// Header click behavior: clicking the current key flips direction,
    /// clicking a new key sorts ascending by it.
    func setSort(_ key: SortKey) {
        if sortKey == key {
            sortAscending.toggle()
        } else {
            sortKey = key
            sortAscending = true
        }
    }

    // MARK: - Quick Look

    func togglePreview() {
        if previewURL != nil {
            previewURL = nil
        } else {
            previewURL = selection.first
        }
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

    private func persistBrowsedFolder() {
        UserDefaults.standard.set(browsedFolder?.path, forKey: Self.folderKey)
    }

    private func restore() {
        let defaults = UserDefaults.standard
        if let paths = defaults.stringArray(forKey: Self.zonesKey) {
            zones = paths
                .map { URL(fileURLWithPath: $0) }
                .filter { FileOperations.isDirectory($0) }
                .map { DropZone(folderURL: $0) }
        }
        if let path = defaults.string(forKey: Self.folderKey) {
            let url = URL(fileURLWithPath: path)
            if FileOperations.isDirectory(url) {
                browsedFolder = url
                folderMonitor = FolderMonitor(url: url) { [weak self] in
                    self?.refresh()
                }
                refresh()
            }
        }
    }
}
