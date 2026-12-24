import SwiftUI

/// The tapped card becomes the connecting screen: it travels out to the edges, its face dissolving into the screen that grows inside it.
struct GrowFromCard<Card: View>: ViewModifier {
    /// The card in global coordinates, nil where nothing was tapped.
    let origin: CGRect?
    @ViewBuilder let card: () -> Card

    @State private var isOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        GeometryReader { screen in
            let full = screen.frame(in: .global)
            let from = origin?.offsetBy(dx: -full.minX, dy: -full.minY)
            let travels = from != nil && !reduceMotion
            let rect = travels && !isOpen ? from ?? .zero : CGRect(origin: .zero, size: full.size)
            let shape = RoundedRectangle(cornerRadius: travels && !isOpen ? 22 : 0, style: .continuous)

            ZStack(alignment: .topLeading) {
                content
                    .frame(width: full.width, height: full.height)
                    // The screen starts small inside the card and grows with it, not just uncovered by it.
                    .scaleEffect(rect.width / max(full.width, 1))
                    .offset(x: rect.midX - full.width / 2, y: rect.midY - full.height / 2)
                    .opacity(travels && !isOpen ? 0 : 1)
                    .mask(alignment: .topLeading) {
                        shape
                            .frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX, y: rect.minY)
                    }
                if travels {
                    card()
                        .frame(width: rect.width, height: rect.height)
                        .clipShape(shape)
                        .offset(x: rect.minX, y: rect.minY)
                        .opacity(isOpen ? 0 : 1)
                        .allowsHitTesting(false)
                }
            }
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(.spring(duration: 0.55, bounce: 0.14)) { isOpen = true } }
    }
}
