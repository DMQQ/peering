import RemoteCore
import SwiftUI

/// A folder's rows as every browser lists them: the way up first, then one row per entry with a rule between each. Each browser draws its own row; meant for a lazy stack, since a listing can be two thousand rows.
struct FolderRows<Row: View>: View {
    let entries: [RemoteDirectoryEntry]
    /// The folder above, or nil where the browser offers no `..` row.
    let parent: String?
    let openParent: (String) -> Void
    @ViewBuilder let row: (RemoteDirectoryEntry) -> Row

    var body: some View {
        if let parent {
            FolderUpRow { openParent(parent) }
            Controls.divider
        }
        ForEach(Array(entries.enumerated()), id: \.element.name) { index, entry in
            if index > 0 { Controls.divider }
            row(entry)
        }
    }
}
