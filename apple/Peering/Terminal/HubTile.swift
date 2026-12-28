import SwiftUI

/// One card of the Agents or Terminals page: a small picture of the session above a footer with its name, outlined, and the source the system zoom opens the session from and shrinks it back into.
struct HubTile<Face: View, Mark: View>: View {
    let id: UUID
    let title: String
    var waitsOnYou = false
    var isTargeted = false
    var isZoomSource = true
    /// `nil` for the usual height on this screen.
    var faceHeight: CGFloat?
    @ViewBuilder let face: Face
    @ViewBuilder let mark: Mark

    private var height: CGFloat { faceHeight ?? (DeviceScene.hasRoomyScreen ? 320 : 230) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            face
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .clipShape(shape)
                .glassSurface(in: shape, tint: waitsOnYou ? ColorPalette.accent : nil)
                .overlay { if isTargeted { shape.fill(.white.opacity(0.08)) } }
                .contentShape(shape)
                .modifier(OptionalChatZoomSource(id: id, isOn: isZoomSource))
            label
        }
    }

    private var label: some View {
        HStack(alignment: .top, spacing: 6) {
            mark.frame(width: 18, height: 18)
            Text(verbatim: title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                // Two lines: an agent's name fills one, and the folder after it is what tells two chats apart.
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if waitsOnYou {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ColorPalette.accent)
                    .accessibilityLabel(Text("Waiting on you"))
            }
        }
        .padding(.horizontal, 6)
    }
}

/// From the top, so a card with a longer name does not push the one beside it down.
let hubTileColumns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2)

private struct OptionalChatZoomSource: ViewModifier {
    let id: UUID
    let isOn: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isOn { content.chatZoomSource(id: id) } else { content }
    }
}
