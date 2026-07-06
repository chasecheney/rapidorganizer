import SwiftUI
import UniformTypeIdentifiers

/// Right pane: Finder-like browser. Drop a folder to browse it; drag files
/// out to the drop zones (hold Option to copy). Space previews the selection.
struct FileBrowserPane: View {
    @EnvironmentObject private var appState: AppState
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()

            if appState.browsedFolder == nil {
                emptyPlaceholder
            } else {
                switch appState.viewMode {
                case .list: FileListView()
                case .icons: FileIconGridView()
                }
            }
        }
        .frame(minWidth: 320)
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color.accentColor, lineWidth: 3)
                    .padding(2)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            FileOperations.loadURLs(from: providers) { urls in
                if let folder = urls.first(where: { FileOperations.isDirectory($0) }) {
                    appState.browse(folder)
                }
            }
            return true
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Button {
                appState.browseParent()
            } label: {
                Image(systemName: "chevron.up")
            }
            .disabled(appState.browsedFolder == nil)
            .help("Go to enclosing folder")

            Text(appState.browsedFolder?.lastPathComponent ?? "No folder")
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()

            if appState.viewMode == .icons {
                HStack(spacing: 4) {
                    Image(systemName: "photo")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    Slider(value: $appState.iconSize, in: 32...128)
                        .frame(width: 110)
                        .help("Icon size")
                    Image(systemName: "photo")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
            }

            Menu {
                ForEach(SortKey.allCases) { key in
                    Button {
                        appState.setSort(key)
                    } label: {
                        if appState.sortKey == key {
                            Label(key.rawValue, systemImage: appState.sortAscending ? "chevron.up" : "chevron.down")
                        } else {
                            Text(key.rawValue)
                        }
                    }
                }
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
            }
            .fixedSize()
            .help("Sort by name, date, or type")

            Picker("View", selection: $appState.viewMode) {
                ForEach(ViewMode.allCases) { mode in
                    Image(systemName: mode.systemImage).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("View as list or icons")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    private var emptyPlaceholder: some View {
        VStack(spacing: 8) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Drop a folder here to browse it")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
    }
}

// MARK: - List view

struct FileListView: View {
    @EnvironmentObject private var appState: AppState

    private let dateWidth: CGFloat = 150
    private let typeWidth: CGFloat = 130

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            List(appState.sortedFiles, selection: $appState.selection) { file in
                FileRow(file: file, dateWidth: dateWidth, typeWidth: typeWidth)
                    .onDrag { NSItemProvider(contentsOf: file.url) ?? NSItemProvider() }
            }
            .listStyle(.inset)
            .alternatingRowBackgrounds()
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            sortButton(.name, title: "Name")
                .frame(maxWidth: .infinity, alignment: .leading)
            sortButton(.date, title: "Date Modified")
                .frame(width: dateWidth, alignment: .leading)
            sortButton(.type, title: "Type")
                .frame(width: typeWidth, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    private func sortButton(_ key: SortKey, title: String) -> some View {
        Button {
            appState.setSort(key)
        } label: {
            HStack(spacing: 3) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                if appState.sortKey == key {
                    Image(systemName: appState.sortAscending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct FileRow: View {
    let file: FileItem
    let dateWidth: CGFloat
    let typeWidth: CGFloat
    @EnvironmentObject private var appState: AppState

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(nsImage: IconCache.icon(for: file.url))
                    .resizable()
                    .frame(width: 16, height: 16)
                Text(file.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(file.dateModified == .distantPast
                 ? "—"
                 : file.dateModified.formatted(date: .abbreviated, time: .shortened))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: dateWidth, alignment: .leading)

            Text(file.typeDescription)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: typeWidth, alignment: .leading)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if file.isDirectory {
                appState.browse(file.url)
            } else {
                NSWorkspace.shared.open(file.url)
            }
        }
    }
}

// MARK: - Icon grid view

struct FileIconGridView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ScrollView {
            let size = CGFloat(appState.iconSize)
            let columns = [GridItem(.adaptive(minimum: size + 40), spacing: 10)]
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(appState.sortedFiles) { file in
                    FileIconCell(file: file, iconSize: size)
                }
            }
            .padding(12)
        }
        .contentShape(Rectangle())
        .onTapGesture { appState.selection = [] }
    }
}

struct FileIconCell: View {
    let file: FileItem
    let iconSize: CGFloat
    @EnvironmentObject private var appState: AppState

    private var isSelected: Bool { appState.selection.contains(file.url) }

    var body: some View {
        VStack(spacing: 5) {
            Image(nsImage: IconCache.icon(for: file.url))
                .resizable()
                .frame(width: iconSize, height: iconSize)
            Text(file.name)
                .font(.caption)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .truncationMode(.middle)
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor.opacity(0.25) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if file.isDirectory {
                appState.browse(file.url)
            } else {
                NSWorkspace.shared.open(file.url)
            }
        }
        .simultaneousGesture(
            TapGesture().onEnded {
                if NSEvent.modifierFlags.contains(.command) {
                    if isSelected {
                        appState.selection.remove(file.url)
                    } else {
                        appState.selection.insert(file.url)
                    }
                } else {
                    appState.selection = [file.url]
                }
            }
        )
        .onDrag { NSItemProvider(contentsOf: file.url) ?? NSItemProvider() }
    }
}
