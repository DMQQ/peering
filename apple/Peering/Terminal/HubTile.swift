import SwiftUI

/// One card of the Agents or Terminals page: a small picture of the session above a footer with its name, outlined, and the source the system zoom opens the session from and shrinks it back into.
struct HubTile<Face: View, Mark: View>: View {
    let id: UUID
    let title: String
    var waitsOnYou = false
    var isTargeted = false
    var isZoomSource = true
    @ViewBuilder let face: Face
    @ViewBuilder let mark: Mark

    static var height: CGFloat { 230 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            face
                .frame(maxWidth: .infinity)
                .frame(height: Self.height)
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(waitsOnYou ? AnyShapeStyle(ColorPalette.accent) : AnyShapeStyle(.white.opacity(0.14)), lineWidth: waitsOnYou ? 1.5 : 1)
                }
                .overlay { if isTargeted { shape.fill(.white.opacity(0.08)) } }
                .contentShape(shape)
                .modifier(OptionalChatZoomSource(id: id, isOn: isZoomSource))
            label
        }
    }

    private var label: some View {
        HStack(spacing: 6) {
            mark.frame(width: 18, height: 18)
            Text(verbatim: title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(1)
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

let hubTileColumns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

private struct OptionalChatZoomSource: ViewModifier {
    let id: UUID
    let isOn: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isOn { content.chatZoomSource(id: id) } else { content }
    }
}
