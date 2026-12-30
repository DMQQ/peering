import SwiftUI

/// The tapped card opens into the connecting screen: its edges travel to the screen's, its words fade, and its Mac flies to the middle (see ``ConnectingStage``). Going back runs the same way.
struct MacGrowFromCard<Card: View>: ViewModifier {
    /// The card and its little screen in global coordinates, nil where nothing was tapped.
    let origin: CGRect?
    let macOrigin: CGRect?
    var isReturning = false
    var onLanded: () -> Void = {}
    /// The card without its Mac, which is the screen's to draw.
    @ViewBuilder let card: () -> Card

    @State private var isOpen = false
    /// Set once it has arrived: corners stay round the whole way, and only then square off to fill the screen.
    @State private var isSettled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static var travel: Animation { .spring(duration: 0.5, bounce: 0.1) }

    func body(content: Content) -> some View {
        GeometryReader { screen in
            let full = screen.frame(in: .global)
            let from = origin?.offsetBy(dx: -full.minX, dy: -full.minY)
            let travels = from != nil && !reduceMotion
            let isInCard = travels && !isOpen
            let rect = isInCard ? from ?? .zero : CGRect(origin: .zero, size: full.size)
            let shape = RoundedRectangle(cornerRadius: isInCard ? 26 : isSettled ? 0 : 48, style: .continuous)

            ZStack(alignment: .topLeading) {
                content
                    .environment(\.stageArrival, StageArrival(source: travels ? macOrigin : nil, isLanded: !isInCard))
                    .frame(width: full.width, height: full.height)
                    .background(alignment: .topLeading) {
                        if travels, let from {
                            card()
                                .frame(width: from.width, height: from.height)
                                .offset(x: from.minX, y: from.minY)
                                .opacity(isOpen ? 0 : 1)
                                .allowsHitTesting(false)
                        }
                    }
                    .mask(alignment: .topLeading) {
                        shape
                            .frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX, y: rect.minY)
                    }
            }
        }
        .ignoresSafeArea()
        .onAppear { open() }
        .onChange(of: isReturning) { _, returning in
            guard returning else { return open() }
            isSettled = false
            withAnimation(Self.travel) { isOpen = false }
        }
    }

    private func open() {
        withAnimation(Self.travel) {
            isOpen = true
        } completion: {
            guard isOpen else { return }
            isSettled = true
            onLanded()
        }
    }
}
