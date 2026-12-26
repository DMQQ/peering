import SwiftUI

extension SessionSurface {
    var statusCardLayout: some View {
        VStack(alignment: .leading, spacing: 14) {
            statusCardHeader
            panelInfoTiles
            Controls.divider
            if canChangeScreenScale {
                screenScaleRow
            }
            Controls.divider
            statusCardGrid
            Controls.divider
            // A hold, not a tap or a slide: a stray thumb lands on the card.
            HoldToDisconnectButton(onHoldingChanged: holdStatusBarOpen) { model.disconnect() }
        }
    }

    private var statusCardHeader: some View {
        HStack(spacing: 10) {
            MacAvatar(
                wallpaper: model.currentHostID.flatMap(WallpaperStore.cached(hostID:)),
                stateTint: connectionDotTint,
                size: 40,
                cornerRadius: deviceIsLandscape && !DeviceScene.isBookShaped ? 12 : nil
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
    private var statusCardGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            AnyView(panelTiles)
        }
    }
}
