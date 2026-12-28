import SwiftUI

extension View {
    /// A capsule button drawn in glass; a tint makes it the screen's main or dangerous action.
    func glassButton(tint: Color? = nil, height: CGFloat = 52, sideMargin: CGFloat = 16) -> some View {
        font(.system(size: height < 48 ? 13 : 16, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, sideMargin)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .glassSurface(in: Capsule(), interactive: true, tint: tint)
            .contentShape(Capsule())
    }
}
