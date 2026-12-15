import SwiftUI

/// The way up in the bar's corner for the Files tab; the large title itself belongs to the hub, which names the tab.
struct FilesLargeHeader: ViewModifier {
    let path: String?
    let floor: String?
    let openParent: (String) -> Void

    private var parent: String? {
        guard let path, path.hasPrefix("/"), path != "/", path != floor else { return nil }
        let up = (path as NSString).deletingLastPathComponent
        return up.isEmpty ? "/" : up
    }

    func body(content: Content) -> some View {
        content.toolbar {
            if let parent {
                ToolbarItem(placement: .topBarLeading) {
                    Button { openParent(parent) } label: { Image(systemName: "chevron.left") }
                        .accessibilityLabel("Back to \(FolderTopBar.title(of: parent, floor: floor))")
                }
            }
        }
    }
}
