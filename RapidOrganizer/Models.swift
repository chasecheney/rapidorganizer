import Foundation

/// A target folder shown in the left pane. Files dropped on it are moved
/// (or copied, when Option is held) into `folderURL`.
struct DropZone: Identifiable, Equatable {
    let id = UUID()
    let folderURL: URL

    var name: String { folderURL.lastPathComponent }
    var path: String { folderURL.path }
}

/// One entry in the browsed folder.
struct FileItem: Identifiable, Hashable {
    let url: URL
    let name: String
    let isDirectory: Bool
    let dateModified: Date
    let typeDescription: String
    let size: Int64

    var id: URL { url }
}

enum SortKey: String, CaseIterable, Identifiable {
    case name = "Name"
    case date = "Date"
    case type = "Type"

    var id: String { rawValue }
}

enum ViewMode: String, CaseIterable, Identifiable {
    case list = "List"
    case icons = "Icons"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .list: return "list.bullet"
        case .icons: return "square.grid.2x2"
        }
    }
}
