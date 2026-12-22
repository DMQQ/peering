import PeeringKit
import RemoteCore
import SwiftUI

extension SourcesPanel {
    /// Row heights taken in turn, so the windows sit loosely, some larger than their neighbours, as they do in Mission Control.
    private static let cloudHeights: [CGFloat] = [112, 144, 96, 128]

    /// Every window of every application in one flow, each at its own shape, with its application's icon by its name.
    @ViewBuilder
    var windowCloud: some View {
        let windows = filteredGroups.flatMap(\.windows)
        if !windows.isEmpty {
            let icons = Dictionary(
                filteredGroups.flatMap { group in group.windows.map { ($0.id, group.iconPNGData) } },
                uniquingKeysWith: { first, _ in first }
            )
            let rows = JustifiedRows.pack(
                aspects: windows.map { Self.tileShape(for: $0) },
                width: cloudWidth,
                targetHeights: Self.cloudHeights,
                gap: Self.tileGap
            )
            VStack(alignment: .leading, spacing: 14) {
                ForEach(rows, id: \.indices.lowerBound) { row in
                    HStack(alignment: .top, spacing: Self.tileGap) {
                        ForEach(windows[row.indices]) { window in
                            previewTile(window, fallbackIcon: "macwindow", height: row.height, appIcon: icons[window.id] ?? window.iconPNGData)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                Color.clear.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                    if abs(width - cloudWidth) > 0.5 { cloudWidth = width }
                }
            }
        }
    }
}
