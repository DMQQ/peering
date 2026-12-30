import PeeringKit
import SwiftUI

extension SessionSurface {
    @ViewBuilder var panelTiles: some View {
        soundButton
        Button { ScreenshotShare.present(hostName: model.hostName) } label: {
            PanelTileLabel(title: "Screenshot", systemImage: "camera")
                .foregroundStyle(ColorPalette.ink)
                .panelTile()
        }
        .buttonStyle(RailButtonStyle(scale: 0.94))
        .accessibilityLabel("Take screenshot")
        if pictureViewport.isZoomedIn {
            Button { resetPicture() } label: {
                FollowsPicture {
                    PanelTileLabel(title: "\(Int((zoom * 100).rounded()))%", systemImage: "arrow.counterclockwise", isVerbatim: true)
                }
                    .monospacedDigit()
                    .foregroundStyle(ColorPalette.ink)
                    .panelTile()
            }
            .buttonStyle(RailButtonStyle(scale: 0.94))
            .accessibilityLabel("Reset zoom")
        }
        actionChip(String(localized: "Immersive"), systemImage: "arrow.up.left.and.arrow.down.right") {
            enterImmersive()
        }
        actionChip(String(localized: "Lock"), systemImage: "lock.fill") { model.lockMac() }
        actionChip(
            model.privacyModeEnabled ? String(localized: "Restore") : String(localized: "Darken"),
            systemImage: model.privacyModeEnabled ? "sun.max" : "sun.min"
        ) {
            model.setPrivacyMode(!model.privacyModeEnabled)
        }
        actionChip(String(localized: "Connect"), systemImage: "macbook.and.iphone") {
            model.stepAwayFromSession()
        }
        actionChip(
            String(localized: "Terminal"),
            systemImage: terminalRunning > 0 ? "terminal.fill" : "terminal",
            tint: terminalWantsAttention ? .orange : nil
        ) {
            showsTerminals = true
        }
        actionChip(String(localized: "Mode"), systemImage: "square.grid.2x2") {
            openModePicker()
        }
        if canReturnToMosaic {
            actionChip(String(localized: "Mosaic"), systemImage: "rectangle.split.2x2", tint: ColorPalette.accent) {
                animateBackToMosaic()
            }
        }
    }
}
