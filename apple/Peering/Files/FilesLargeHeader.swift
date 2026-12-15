import SwiftUI

/// The Files tab's title, drawn as the Agents and Terminals pages draw theirs: the folder's name large, the way up beside it and where the folder sits under it.
struct FilesLargeHeader: View {
    let path: String?
    let floor: String?
    let host: String?
    let openParent: (String) -> Void

    private var parent: String? {
        guard let path, path.hasPrefix("/"), path != "/", path != floor else { return nil }
        let up = (path as NSString).deletingLastPathComponent
        return up.isEmpty ? "/" : up
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let parent {
                Button { openParent(parent) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(ColorPalette.ink)
                        .frame(width: 44, height: 44)
                        .glassSurface(in: Circle(), interactive: true)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to \(FolderTopBar.title(of: parent, floor: floor))")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(FolderTopBar.title(of: path, floor: floor))
                    .font(DisplayFont.display(34))
                    .tracking(-0.8)
                    .foregroundStyle(ColorPalette.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: FolderTopBar.trail(of: path, floor: floor) ?? host.map { String(localized: "Folders on \($0)") } ?? String(localized: "Folders on your Mac"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}
