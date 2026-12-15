import SwiftUI

/// A card drawn as a small Mac window: a title bar led by the three dots, a hairline under it, the content, and an outline.
struct WindowFrame<Bar: View, Content: View>: View {
    var cornerRadius: CGFloat = 20
    var barHeight: CGFloat = 46
    @ViewBuilder let bar: Bar
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                WindowDots()
                bar
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: barHeight)
            .background(.white.opacity(0.04))
            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            content
        }
        .frame(maxWidth: .infinity)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom)
            )
        }
        .contentShape(shape)
    }
}

extension WindowFrame where Bar == EmptyView {
    /// A bar with the dots alone, for a card whose name is shown elsewhere.
    init(cornerRadius: CGFloat = 20, barHeight: CGFloat = 46, @ViewBuilder content: () -> Content) {
        self.init(cornerRadius: cornerRadius, barHeight: barHeight, bar: { EmptyView() }, content: content)
    }
}
