import Foundation
import AppKit
import UniformTypeIdentifiers

enum FileOperations {

    static func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    /// Resolves file URLs from drag-and-drop item providers, then calls
    /// `completion` on the main queue.
    static func loadURLs(from providers: [NSItemProvider], completion: @escaping ([URL]) -> Void) {
        var urls: [URL] = []
        let lock = NSLock()
        let group = DispatchGroup()

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                var url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let itemURL = item as? URL {
                    url = itemURL
                }
                if let url {
                    lock.lock()
                    urls.append(url.standardizedFileURL)
                    lock.unlock()
                }
            }
        }

        group.notify(queue: .main) { completion(urls) }
    }

    /// Returns a destination URL inside `folder` that does not collide with
    /// an existing file, appending " 2", " 3", ... when needed (Finder-style).
    static func uniqueDestination(for source: URL, in folder: URL) -> URL {
        let fm = FileManager.default
        var candidate = folder.appendingPathComponent(source.lastPathComponent)
        guard fm.fileExists(atPath: candidate.path) else { return candidate }

        let ext = source.pathExtension
        let base = source.deletingPathExtension().lastPathComponent
        var counter = 2
        repeat {
            let name = ext.isEmpty ? "\(base) \(counter)" : "\(base) \(counter).\(ext)"
            candidate = folder.appendingPathComponent(name)
            counter += 1
        } while fm.fileExists(atPath: candidate.path)
        return candidate
    }

    /// Moves (or copies) `sources` into `folder`. Returns the URLs that were
    /// successfully transferred. Skips no-ops and moves of a folder into itself.
    @discardableResult
    static func transfer(_ sources: [URL], to folder: URL, copy: Bool) -> [URL] {
        let fm = FileManager.default
        let destFolder = folder.standardizedFileURL
        var transferred: [URL] = []

        for source in sources {
            let src = source.standardizedFileURL

            // Never move/copy a folder into itself or a descendant of itself.
            if destFolder == src || destFolder.path.hasPrefix(src.path + "/") { continue }

            // Moving a file to the folder it is already in is a no-op.
            if !copy && src.deletingLastPathComponent() == destFolder { continue }

            let destination = uniqueDestination(for: src, in: destFolder)
            do {
                if copy {
                    try fm.copyItem(at: src, to: destination)
                } else {
                    try fm.moveItem(at: src, to: destination)
                }
                transferred.append(destination)
            } catch {
                NSLog("RapidOrganizer transfer failed for \(src.path): \(error.localizedDescription)")
            }
        }
        return transferred
    }
}

/// Caches Finder-style file icons so scrolling large folders stays fast.
enum IconCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func icon(for url: URL) -> NSImage {
        let key = url.path as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        cache.setObject(icon, forKey: key)
        return icon
    }
}

/// Watches a folder and fires `onChange` when its contents change,
/// so the browser refreshes automatically after external edits.
final class FolderMonitor {
    private let source: DispatchSourceFileSystemObject

    init?(url: URL, onChange: @escaping () -> Void) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete],
            queue: .main
        )
        source.setEventHandler(handler: onChange)
        source.setCancelHandler { close(fd) }
        source.resume()
    }

    deinit { source.cancel() }
}
