import SwiftUI

/// The trackpad's dock for a short screen: a scrolling glass column beside the pad, since a bottom dock that opens into three rows would cover most of a landscape phone.
struct RemoteDockSideRail: View {
    let items: [RemoteDockItem]
    let openPanel: RemoteDockPanel?

    static let width: CGFloat = 2 * 76 + 2 * ChromeMetrics.railPadding

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ChromeMetrics.cornerRadius, style: .continuous)
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 2), spacing: ChromeMetrics.buttonGap) {
                ForEach(items) { item in
                    RailButton(icon: item.icon, label: item.label, spokenLabel: item.spokenLabel, selected: item.panel != nil && item.panel == openPanel, action: item.action)
                }
            }
            .padding(ChromeMetrics.railPadding)
        }
        .frame(width: Self.width)
        .clipShape(shape)
        .background { Color.clear.glassSurface(in: shape) }
    }
}

#if DEBUG
#Preview("Apps open") {
    RemoteDockSideRail(
        items: RemoteDockItem.all(
            desktops: (count: 4, current: 2),
            actions: RemoteDockControlActions(onKeyboard: {}, onDesktops: {}, onApps: {}, onShortcuts: {}, onArrows: {}, onKey: { _ in })
        ),
        openPanel: .apps
    )
    .frame(height: 360)
    .background(ColorPalette.backdrop)
    .preferredColorScheme(.dark)
}
#endif
