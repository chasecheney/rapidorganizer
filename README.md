# Rapid Organizer

A macOS rapid file organizer. Drag folders in to create drop zones, browse any folder Finder-style, and fling files into zones to move (or ⌥-copy) them.

## Requirements

- macOS 14 (Sonoma) or later
- Xcode 15 or later

## Build & Run

1. Open `RapidOrganizer.xcodeproj` in Xcode.
2. Press **⌘R**.

The project uses ad-hoc code signing, so no developer account is needed. App Sandbox is disabled so the app can move files anywhere you can.

## How to use

**Drop zones (left pane)**

- Drag a folder from Finder onto the dashed target to create a zone.
- Drop files or folders onto a zone to **move** them into that folder — hold **⌥ Option** to **copy** instead.
- Zones share the pane height equally (never below 50 pt; the stack scrolls past that).
- Right-click a zone to remove it (the folder itself is untouched).

**File browser (right pane)**

- Drag a folder from Finder anywhere onto the pane to browse it.
- Toggle list / icon view; in icon view use the slider to resize icons (32–128 pt).
- Sort by name, date, or type via the sort menu or by clicking list column headers (click again to reverse).
- Select a file and press **Space** for a Quick Look preview.
- Double-click a folder to enter it; use the ↑ button to go up. Double-click a file to open it.
- Drag files from the browser onto a drop zone to move them; hold **⌥ Option** while dropping to copy.

Zones and the browsed folder are remembered between launches.

## Project layout

```
RapidOrganizer/
├── RapidOrganizerApp.swift   # App entry point
├── ContentView.swift         # Split layout + Quick Look / Space shortcut
├── Models.swift              # DropZone, FileItem, sort & view enums
├── AppState.swift            # Observable app state: zones, browsing, sorting
├── DropZonePane.swift        # Left pane: zones + add-zone target
├── FileBrowserPane.swift     # Right pane: toolbar, list & icon views
└── FileOperations.swift      # Move/copy, drag-URL loading, icon cache, folder watcher
```
