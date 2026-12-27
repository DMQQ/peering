import RemoteCore
import SwiftUI

extension FileBrowserPanel {
    /// The long-press menu: what can be done to an entry.
    @ViewBuilder
    func menuItems(for entry: RemoteDirectoryEntry) -> some View {
        if let onDownload {
            Button(entry.isDirectory ? "Download as zip" : "Download", systemImage: "arrow.down.circle") {
                onDownload(entry)
            }
            .menuInk()
        }
        if entry.isDirectory, onUploadInto != nil {
            Button("Upload here", systemImage: "arrow.up.circle") {
                uploadTarget = childPath(entry.name, of: path)
                showsImporter = true
            }
            .menuInk()
            .disabled(isChanging)
            Button("Upload photos here", systemImage: "photo.on.rectangle") {
                uploadTarget = childPath(entry.name, of: path)
                showsPhotos = true
            }
            .menuInk()
            .disabled(isChanging)
        }

        if onRename != nil {
            Button("Rename", systemImage: "character.cursor.ibeam") {
                nameDraft = entry.name
                pendingRename = entry
            }
            .menuInk()
            // Like the uploads above: a change made under a folder run takes the slot the run is waiting on, and nothing wakes the run when it clears.
            .disabled(isChanging)
            Button("Delete", systemImage: "trash", role: .destructive) {
                pendingDelete = entry
            }
            // `role:` colours the label and not the glyph, so a destructive item needs both (see `Theme.menuDanger`).
            .menuDanger()
            .disabled(isChanging)
        }

        if let onRevealPath {
            Button("Put path in command line", systemImage: "arrow.up.forward.square") {
                onRevealPath(childPath(entry.name, of: path))
            }
            .menuInk()
        }
    }
}

extension View {
    /// A file with a ``FileBrowserPanel/peek`` also shows a preview above the menu; a folder, or a browser with none, shows only the menu.
    @ViewBuilder
    func entryMenu(for entry: RemoteDirectoryEntry, in panel: FileBrowserPanel) -> some View {
        if let peek = panel.peek, !entry.isDirectory {
            contextMenu {
                panel.menuItems(for: entry)
            } preview: {
                peek(entry)
            }
        } else {
            contextMenu { panel.menuItems(for: entry) }
        }
    }
}
