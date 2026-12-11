import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// The window being cast, when the Mac is showing one window and nothing else.
    private var castWindowID: UInt32? {
        // The picture's own source, not the one asked for: while an arrangement is up the ask can still name a window.
        guard model.phase == .ready, interactionMode == .control, model.pictureMosaicLayout == nil,
              let source = model.picture?.sourceID, source.hasPrefix("window:"), source == model.activeSourceID
        else { return nil }
        return UInt32(source.dropFirst("window:".count))
    }

    static let windowControlsHeight: CGFloat = 44

    private static var safeAreaTop: CGFloat {
        SceneInsets.shared.refreshSoon()
        return SceneInsets.shared.top
    }

    /// Back to the Mac's main display (the window stays open) and close, on the line just above the window's top left corner, held below the status bar. Minimise and zoom mean nothing for a window shown on its own.
    /// Hidden while zoomed in: the window's top is then off screen and the bar slid under the floating header.
    @ViewBuilder
    var windowControls: some View {
        if effectiveZoom <= 1.01, let windowID = castWindowID,
           let rect = CanvasGeometry.rect(
               normalized: NormalizedRect(x: 0, y: 0, width: 1, height: 1),
               bounds: canvasSize, pixelSize: model.capturePixelSize, zoom: effectiveZoom, pan: pan
           ),
           rect.maxY > 60, rect.minY < canvasSize.height - 60 {
            let top = max(rect.minY - Self.windowControlsHeight - 2, Self.safeAreaTop + 2)
            let leading = min(max(rect.minX, 8), max(canvasSize.width - 120, 8))
            let mainDisplay = model.catalog?.displays.first?.source
            WindowControlBar(
                appName: model.catalog?.descriptor(for: .window(windowID))?.subtitle,
                maximumNameWidth: canvasSize.width - leading - 16 - 72,
                back: mainDisplay.map { display in { model.selectSource(display) } },
                close: { model.closeWindow(windowID) }
            )
            .fixedSize()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.leading, leading)
            .padding(.top, top)
            // The picture's rectangle is measured from the screen's own corner, so the safe area must not move this.
            .ignoresSafeArea()
            .transition(.blurReplace)
        }
    }
}

private struct WindowControlBar: View {
    let appName: String?
    let maximumNameWidth: CGFloat
    let back: (() -> Void)?
    let close: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            if let back {
                control("chevron.left", label: String(localized: "Back to the desktop"), action: back)
            }
            if let appName, !appName.isEmpty {
                Text(appName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .frame(maxWidth: max(maximumNameWidth, 40), alignment: .leading)
                    .padding(.horizontal, back == nil ? 8 : 2)
            }
            control("xmark", label: String(localized: "Close window"), action: close)
        }
        .padding(.horizontal, 2)
        .glassSurface(in: Capsule())
    }

    private func control(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // The disc is what the eye finds; the frame around it is what a thumb hits, the 44 points a touch target needs.
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 34, height: 34)
                .background(ColorPalette.surface, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.8, haptic: true))
        .accessibilityLabel(label)
    }
}
