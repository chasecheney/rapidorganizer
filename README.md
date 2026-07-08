# Rapid Organizer

A macOS rapid file organizer: a persistent floating window of drop zones. Drag files from Finder onto a zone to move them there (hold ⌥ to copy).

## Requirements

- macOS 14 (Sonoma) or later
- Xcode 15 or later

## Build & Run

1. Open `RapidOrganizer.xcodeproj` in Xcode.
2. Press **⌘R**.

The app runs in the App Sandbox (required for Mac App Store distribution). Drag-and-drop grants it access to the files and folders you hand it, and drop-zone folders are remembered across launches via security-scoped bookmarks.

## How to use

- The window floats above other apps (including Finder) and follows you across Spaces, so it's always ready as a drop target. Its position and size are remembered between launches.
- Drag a folder from Finder onto the dashed target to create a drop zone.
- Drop files or folders onto a zone to **move** them into that folder — hold **⌥ Option** to **copy** instead.
- Zones share the window height equally (never below 50 pt; the stack scrolls past that).
- Right-click a zone to remove it (the folder itself is untouched), move it up/down, or reveal it in Finder.
- **Reorder zones** by dragging a zone up or down — an insertion line shows where it will land.
- **Separators:** drag the small bar at the bottom of the window up between two zones to add a visual separator there. Drag a placed separator to move it, drag it back down to the bottom bar (it tints red) or right-click it to remove it.
- Zones and separators are remembered between launches.

## Project layout

```
RapidOrganizer/
├── RapidOrganizerApp.swift   # App entry point (single floating window scene)
├── ContentView.swift         # Window content + floating-panel configuration
├── Models.swift              # DropZone model
├── AppState.swift            # Observable app state: zones, status message
├── DropZonePane.swift        # Drop zones + add-zone target
└── FileOperations.swift      # Move/copy, drag-URL loading
```
