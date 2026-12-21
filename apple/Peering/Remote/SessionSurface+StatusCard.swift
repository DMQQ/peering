import SwiftUI

extension SessionSurface {
    /// One column in portrait, where the card is wide and has height to spare. Held sideways the card has the opposite: the facts and the slider on top, the actions in one wide row below.
    @ViewBuilder
    var statusCardLayout: some View {
        if deviceIsLandscape, !DeviceScene.isBookShaped {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 18) {
                    statusCardHeader.frame(width: 240)
                    panelInfoTiles
                }
                if canChangeScreenScale {
                    Controls.divider
                    screenScaleRow
                }
                Controls.divider
                statusCardGrid(columns: (expandedPanelWidth(availableWidth: canvasSize.width) ?? 0) >= 560 ? 8 : 4)
                // A hold, not a tap or a slide: a stray thumb lands on the card.
                HoldToDisconnectButton { model.disconnect() }
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                statusCardHeader
                panelInfoTiles
                Controls.divider
                if canChangeScreenScale {
                    screenScaleRow
                    Controls.divider
                }
                statusCardGrid(columns: 4)
                Controls.divider
                HoldToDisconnectButton { model.disconnect() }
            }
        }
    }

    private var statusCardHeader: some View {
        HStack(spacing: 10) {
            MacAvatar(
                wallpaper: model.currentHostID.flatMap(WallpaperStore.cached(hostID:)),
                stateTint: connectionDotTint,
                size: 40
            )
            .accessibilityLabel(connectionDotLabel)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.shownHostName ?? "Mac")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let screen = model.activeSourceTitle {
                    Text(screen)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
        }
    }

    /// Erased as a crash fix: the panel's mangled type grew too deep, and demangling it overflowed the main thread's stack (SIGSEGV in `decodeMangledType` under `AnyView` less views).
    private func statusCardGrid(columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
            AnyView(panelTiles)
        }
    }
}
