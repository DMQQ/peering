import SwiftUI

extension View {
    /// For a picture inside a tour page: it lags behind its frame as the page travels.
    func pageLag(isOn: Bool) -> some View {
        visualEffect { content, proxy in
            let travel = isOn ? proxy.frame(in: .scrollView(axis: .horizontal)).minX : 0
            return content
                .scaleEffect(1 + min(abs(travel) / max(proxy.size.width, 1), 1) * 0.25)
                .offset(x: -travel * 0.6)
        }
    }

    /// For that picture's whole card: it turns and draws back as it leaves, so the change is seen whatever the picture is of.
    func pageTurn(isOn: Bool) -> some View {
        scrollTransition(.interactive, axis: .horizontal) { content, phase in
            let turn = isOn ? phase.value : 0
            return content
                .scaleEffect(1 - abs(turn) * 0.18)
                .rotation3DEffect(.degrees(turn * -30), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                .opacity(1 - abs(turn) * 0.5)
        }
    }
}
