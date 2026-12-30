import RemoteCore
import SwiftUI

/// The four arrow keys in a small card standing on the dock's Arrows button, laid out as on a keyboard. It stays up while they are pressed.
struct RemoteDockArrows: View {
    /// Where the Arrows button is, across from the card's middle. Nil beside the side rail, where the card points at nothing.
    var tipOffset: CGFloat?
    let press: (RemoteDockKey) -> Void

    private static let key = CGSize(width: 58, height: 50)
    private static let gap: CGFloat = 6
    private static let padding: CGFloat = 12
    static let width = key.width * 3 + gap * 2 + padding * 2

    var body: some View {
        VStack(spacing: Self.gap) {
            arrow(.up)
            HStack(spacing: Self.gap) {
                arrow(.left)
                arrow(.down)
                arrow(.right)
            }
        }
        .padding(Self.padding)
        .padding(.bottom, tipOffset == nil ? 0 : CalloutShape.tipHeight)
        .glassSurface(in: CalloutShape(tipOffset: tipOffset ?? 0, hasTip: tipOffset != nil))
    }

    private func arrow(_ key: RemoteDockKey) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return RepeatingKey(label: key.label, press: { press(key) }) { isDown in
            Image(systemName: key.symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .frame(width: Self.key.width, height: Self.key.height)
                .background(.white.opacity(isDown ? 0.24 : 0.1), in: shape)
                .scaleEffect(isDown ? 0.94 : 1)
                .contentShape(shape)
        }
    }

    /// Over the Arrows button, the last of the dock's first row, and no further out than the dock's own end.
    static func place(dockWidth: CGFloat) -> (card: CGFloat, tip: CGFloat) {
        let columns = CGFloat(ChromeMetrics.dockColumns)
        let button = (dockWidth - 2 * ChromeMetrics.railSidePadding) / columns * (columns - 1) / 2
        let card = min(button, max(0, (dockWidth - width) / 2))
        return (card, button - card)
    }
}

#if DEBUG
#Preview("Over the dock") {
    RemoteDockArrows(tipOffset: 60, press: { _ in })
        .padding()
        .background(ColorPalette.backdrop)
        .preferredColorScheme(.dark)
}
#endif
