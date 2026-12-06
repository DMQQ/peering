import SwiftUI

extension SessionSurface {
    /// The keyboard bar while the drawn Mac keyboard is in use: the field on its own row, the bar's buttons under it, then the keys, reaching both edges and the bottom of the screen. The keyboard has its own delete and modifiers, so the bar shows neither.
    var macKeyboardBar: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: ChromeMetrics.cornerRadius, topTrailingRadius: ChromeMetrics.cornerRadius, style: .continuous)
        return VStack(spacing: 10) {
            ZStack {
                keyboardField
                    .opacity(dictation.isActive ? 0 : 1)
                    .allowsHitTesting(!dictation.isActive)
                dictationOverlay
            }
            .animation(Motion.settle, value: dictation.state)
            HStack(spacing: 8) {
                compactCapButton(icon: "keyboard.chevron.compact.down") { model.showKeyboard = false }
                    .accessibilityLabel("Hide keyboard")
                dictationButton
                keyboardSwitchButton
                Spacer(minLength: 0)
                compactCapButton(icon: "return", filled: true) { model.pressReturn() }
                    .accessibilityLabel("Enter")
            }
            if !dictation.isListeningUI {
                MacKeyboardView()
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .background { Color.clear.glassSurface(in: shape).ignoresSafeArea(edges: .bottom) }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { keyboardBarTop = $0 }
    }
}
