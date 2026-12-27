import SwiftUI

/// One of the Mac's apps in a dock: its icon, ringed while it is the picture, with the open mark between the icon and the screen edge its dock rests against, as the Mac's own Dock draws it.
struct DockAppLabel: View {
    let app: DockApp
    let isOnScreen: Bool
    let isLaunching: Bool
    /// The way the dock runs: across the screen for the row, down it for the landscape rail.
    var axis = Axis.horizontal
    /// Counted on the icon in the rail when there is more than one. The row has no room for it.
    var windowCount = 0

    static let rowIconSize: CGFloat = 40
    /// Inset from the rail's buttons by the rail's own side padding, so the open mark sits centred on the line between the two, as far from the glass edge as from the icon.
    static let railIconSize = RailMetrics.roomy.width - ChromeMetrics.railSidePadding * 4

    var body: some View {
        switch axis {
        case .horizontal:
            VStack(spacing: 3) {
                icon(size: Self.rowIconSize, showsTile: false)
                openMark
            }
            .frame(maxWidth: .infinity, minHeight: ChromeMetrics.buttonHeight)
            .contentShape(Rectangle())
        case .vertical:
            icon(size: Self.railIconSize, showsTile: true)
                .overlay(alignment: .topTrailing) { windowBadge }
                .padding(.horizontal, ChromeMetrics.railSidePadding)
                .padding(.vertical, 3)
                .overlay(alignment: .leading) {
                    openMark.alignmentGuide(.leading) { $0[HorizontalAlignment.center] }
                }
                .contentShape(Rectangle())
                .animation(Motion.tap, value: isOnScreen)
        }
    }

    private func icon(size: CGFloat, showsTile: Bool) -> some View {
        let corner = size * (11.0 / 42.0)
        return ApplicationIcon(data: app.icon, fallback: "app", size: size, showsTile: showsTile)
            .overlay {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(isOnScreen ? ColorPalette.accent : .clear, lineWidth: 3)
            }
            .modifier(LaunchSpinner(isLaunching: isLaunching, cornerRadius: corner))
    }

    private var openMark: some View {
        Circle()
            .fill(.white.opacity(0.75))
            .frame(width: 4, height: 4)
            .opacity(app.isRunning ? 1 : 0)
    }

    @ViewBuilder private var windowBadge: some View {
        if windowCount > 1 {
            Text("\(windowCount)")
                .font(.system(size: 9, weight: .bold).monospacedDigit())
                .foregroundStyle(ColorPalette.onInk)
                .padding(.horizontal, 4)
                .frame(minWidth: 14, minHeight: 14)
                .background(ColorPalette.accent, in: Capsule())
                .offset(x: 2, y: -2)
        }
    }
}
