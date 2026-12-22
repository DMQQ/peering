import PeeringKit
import RemoteCore
import SwiftUI

extension SourcesPanel {
    /// Row heights taken in turn, so the windows sit loosely, some larger than their neighbours, as they do in Mission Control.
    private static let cloudHeights: [CGFloat] = [112, 144, 96, 128]

    /// Every window of every application in one flow, each at its own shape. Applications are the chips above, not headings between.
    @ViewBuilder
    var windowCloud: some View {
        let windows = filteredGroups.flatMap(\.windows)
        if !windows.isEmpty {
            let rows = JustifiedRows.pack(
                aspects: windows.map { Self.tileShape(for: $0) },
                width: cloudWidth,
                targetHeights: Self.cloudHeights,
                gap: Self.tileGap
            )
            VStack(alignment: .leading, spacing: 14) {
                ForEach(rows, id: \.indices.lowerBound) { row in
                    HStack(alignment: .top, spacing: Self.tileGap) {
                        ForEach(windows[row.indices]) { previewTile($0, fallbackIcon: "macwindow", height: row.height) }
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

    /// One chip per application: tapping it shares the whole application, as its heading used to.
    @ViewBuilder
    var applicationChips: some View {
        let groups = filteredGroups.filter { $0.application != nil }
        if !groups.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: Self.tileGap) {
                    ForEach(groups) { applicationChip($0) }
                }
                .padding(Self.tileRoom)
            }
            .scrollIndicators(.hidden)
            .padding(-Self.tileRoom)
        }
    }

    @ViewBuilder
    private func applicationChip(_ group: ApplicationGroup) -> some View {
        if let application = group.application {
            let placed = placement(of: application)
            Button { choose(application) } label: {
                HStack(spacing: 7) {
                    ApplicationIcon(data: group.iconPNGData, fallback: "app", size: 22)
                    Text(group.title)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(placed.marked ? ColorPalette.accent : ColorPalette.ink)
                        .lineLimit(1)
                    placeBadge(placed.place)
                }
                .padding(.horizontal, 12)
                .frame(height: 38)
                .glassSurface(in: Capsule(), interactive: true)
                .contentShape(Capsule())
            }
            .buttonStyle(RailButtonStyle(scale: 0.95))
            .contextMenu {
                if let bundle = group.bundleIdentifier {
                    Button(String(localized: "New window"), systemImage: "plus.rectangle.on.rectangle") {
                        model.send(.openNewWindow(bundleIdentifier: bundle))
                        onSelect()
                    }
                }
            }
            .accessibilityLabel(spoken(application))
        }
    }
}
