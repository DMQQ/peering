import PeeringKit
import RemoteCore
import SwiftUI

extension SourcesPanel {
    /// A desktop of a screen, or the screen whole where there are no desktops to show.
    private enum ScreenTile: Identifiable {
        case desktop(SpaceDisplay, index: Int, screen: CaptureSourceDescriptor)
        case screen(CaptureSourceDescriptor)

        var id: String {
            switch self {
            case .desktop(let display, let index, _): "\(display.displayID)-\(index)"
            case .screen(let descriptor): "screen-\(descriptor.source.stableID)"
            }
        }
    }

    /// Every desktop of every screen in one grid, screen by screen: a row per screen left most of each row empty.
    @ViewBuilder
    func screensSection(_ descriptors: [CaptureSourceDescriptor]) -> some View {
        // Real screens only, apart from building a mosaic: a virtual display has its own group otherwise, but a mosaic is picked from tiles with a badge showing where each landed, which that group does not draw.
        let matches = filtered(descriptors).filter { buildingMosaic || !$0.isVirtualDisplay }
        if !matches.isEmpty {
            let tiles = matches.flatMap(screenTiles)
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(String(localized: "Screens"))
                if buildingMosaic {
                    // Said here because the tap moves the Mac: a tile is a live capture, and a desktop not on the display has nothing to capture, so choosing a desktop is choosing which one the screen is on.
                    // The tap is a move, not a second tile: a screen is one source, so a second desktop replaces the first, and doing it quietly would look like a failure.
                    Text("Picking a desktop switches that Mac's screen to it. A screen is in the arrangement once, so picking another of its desktops moves that tile rather than adding one.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                unmarkedScreenChips
                screenGrid(tiles)
            }
        }
    }

    /// A fullscreen app leaves no desktop current, so the screen being watched would carry no mark at all.
    @ViewBuilder
    private var unmarkedScreenChips: some View {
        ForEach(model.catalog?.spaceInfo?.displays.filter { isShowing($0) && $0.current == nil } ?? [], id: \.displayID) {
            chip(for: $0)
        }
    }

    private func screenGrid(_ tiles: [ScreenTile]) -> some View {
        let rows = JustifiedRows.pack(
            aspects: tiles.map(shape),
            width: screensWidth,
            targetHeights: [Self.packedTileHeight],
            gap: Self.tileGap
        )
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(rows, id: \.indices.lowerBound) { row in
                HStack(alignment: .top, spacing: Self.tileGap) {
                    ForEach(tiles[row.indices]) { tile($0, height: row.height) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Color.clear.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                if abs(width - screensWidth) > 0.5 { screensWidth = width }
            }
        }
    }

    /// No desktops when the Mac has no space catalogue, its reader skipped this screen, or a search is on: desktops have no names to match.
    private func screenTiles(_ descriptor: CaptureSourceDescriptor) -> [ScreenTile] {
        guard let info = model.catalog?.spaceInfo,
              Self.showsDesktops(info),
              query.isEmpty,
              let display = info.displays.first(where: { descriptor.source == .display($0.displayID) }),
              display.count > 0
        else { return [.screen(descriptor)] }
        // Offsets rather than `1...count`, an empty range that traps when a display reports nothing.
        return (0..<display.count).map { .desktop(display, index: $0 + 1, screen: descriptor) }
    }

    private func shape(_ tile: ScreenTile) -> CGFloat {
        switch tile {
        case .desktop(let display, let index, _): desktopShape(display, index: index)
        case .screen(let descriptor): Self.tileShape(for: descriptor)
        }
    }

    @ViewBuilder
    private func tile(_ tile: ScreenTile, height: CGFloat) -> some View {
        switch tile {
        case .desktop(let display, let index, let screen):
            desktopTile(
                display,
                index: index,
                screen: screen,
                showsScreenName: (model.catalog?.spaceInfo?.displays.count ?? 0) > 1,
                height: height
            )
        case .screen(let descriptor):
            previewTile(descriptor, fallbackIcon: "display", height: height)
        }
    }
}
