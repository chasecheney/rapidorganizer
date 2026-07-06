import Foundation

/// A target folder shown in the floating window. Files dropped on it are
/// moved (or copied, when Option is held) into `folderURL`.
struct DropZone: Identifiable, Equatable {
    let id = UUID()
    let folderURL: URL

    var name: String { folderURL.lastPathComponent }
    var path: String { folderURL.path }
}
