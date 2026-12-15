import SwiftUI

/// The three buttons at the top left of a Mac window, as beads of clear glass, so a card reads as a window without taking a colour.
struct WindowDots: View {
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { _ in
                Color.clear
                    .frame(width: 9, height: 9)
                    .glassLight(tint: .white.opacity(0.18))
            }
        }
        .glassGroup()
        .accessibilityHidden(true)
    }
}
