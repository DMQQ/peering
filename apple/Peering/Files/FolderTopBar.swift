import SwiftUI

/// Where the browser is, at the top: the folder's name, and on the left a way back to the one above it. For a browser drawn inside a page that has no navigation bar of its own.
struct FolderTopBar: View {
    let path: String?
    /// The folder with no way back from it, which reads as Home.
    let floor: String?
    let openParent: (String) -> Void

    var body: some View {
        ZStack {
            Text(FolderTopBar.title(of: path, floor: floor))
                .font(.headline)
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 96)
                .accessibilityAddTraits(.isHeader)
            HStack {
                if let parent {
                    Button { openParent(parent) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left").fontWeight(.semibold)
                            Text(FolderTopBar.title(of: parent, floor: floor))
                                .lineLimit(1)
                                .frame(maxWidth: 90, alignment: .leading)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(ColorPalette.accent)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back to \(FolderTopBar.title(of: parent, floor: floor))")
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
    }

    private var parent: String? {
        guard let path, path.hasPrefix("/"), path != "/", path != floor else { return nil }
        let up = (path as NSString).deletingLastPathComponent
        return up.isEmpty ? "/" : up
    }

    /// The home folder by what it is rather than by the account's short name.
    static func title(of path: String?, floor: String?) -> String {
        guard let path else { return String(localized: "Files") }
        if path == floor { return String(localized: "Home") }
        return path == "/" ? "/" : (path as NSString).lastPathComponent
    }
}
