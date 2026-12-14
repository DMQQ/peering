import SwiftUI

/// Where the browser is, at the top: the folder's name, and on the left a way back to the one above it. For a browser drawn inside a page that has no navigation bar of its own.
struct FolderTopBar: View {
    let path: String?
    /// The folder with no way back from it, which reads as Home.
    let floor: String?
    let openParent: (String) -> Void

    var body: some View {
        ZStack {
            VStack(spacing: 1) {
                Text(FolderTopBar.title(of: path, floor: floor))
                    .font(.headline)
                    .foregroundStyle(ColorPalette.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityAddTraits(.isHeader)
                if let trail = FolderTopBar.trail(of: path, floor: floor) {
                    Text(trail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
            .padding(.horizontal, 60)
            HStack {
                if let parent {
                    Button { openParent(parent) } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(ColorPalette.ink)
                            .frame(width: 40, height: 40)
                            .glassSurface(in: Circle(), interactive: true)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back to \(FolderTopBar.title(of: parent, floor: floor))")
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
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

    /// The folders above this one, nearest last, so a deep page says where it is and not only its own name.
    static func trail(of path: String?, floor: String?) -> String? {
        guard let path, path != floor, path.hasPrefix("/"), path != "/" else { return nil }
        var names: [String] = []
        var current = (path as NSString).deletingLastPathComponent
        while !current.isEmpty, current != "/" {
            names.append(current == floor ? String(localized: "Home") : (current as NSString).lastPathComponent)
            if current == floor { break }
            current = (current as NSString).deletingLastPathComponent
        }
        let trail = names.reversed().suffix(3).joined(separator: " › ")
        return trail.isEmpty ? nil : trail
    }
}
