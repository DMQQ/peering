import SwiftUI

extension SessionSurface {
    /// The drawn Mac keyboard, docked at the bottom: keys go straight to the Mac, so there is no text field. Clear of both screen edges for a screen protector's rim.
    var macKeyboardBar: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: ChromeMetrics.cornerRadius, topTrailingRadius: ChromeMetrics.cornerRadius, style: .continuous)
        return VStack(spacing: 4) {
            closeHandle
            if dictation.isActive {
                dictationOverlay
            } else {
                MacKeyboardView(
                    keysHeight: macKeysHeight,
                    onSwitchToSystemKeyboard: { withAnimation(Motion.settle) { usesMacKeyboard = false } },
                    onHide: { model.showKeyboard = false },
                    onDictate: { dictation.start { [model] spoken in model.insertDictation(spoken) } }
                )
            }
        }
        .animation(Motion.settle, value: dictation.state)
        .padding(.horizontal, 6)
        .padding(.bottom, 4)
        .background { ColorPalette.backdrop.clipShape(shape).ignoresSafeArea(edges: .bottom) }
        .overlay { shape.stroke(Color.white.opacity(0.08), lineWidth: 1).ignoresSafeArea(edges: .bottom) }
        .padding(.horizontal, 6)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { keyboardBarTop = $0 }
    }

    /// About a third of a portrait screen for the whole sheet; landscape gives the keys half, or they are too short to hit.
    private var macKeysHeight: CGFloat {
        let screenHeight = DeviceScene.window?.screen.bounds.height ?? 800
        return deviceIsLandscape ? screenHeight * 0.5 : screenHeight * 0.27
    }

    /// Tap it or pull it down to close the keyboard.
    private var closeHandle: some View {
        Capsule()
            .fill(Color.white.opacity(0.32))
            .frame(width: 38, height: 5)
            .frame(maxWidth: .infinity)
            .frame(height: 16)
            .contentShape(Rectangle())
            .onTapGesture { model.showKeyboard = false }
            .gesture(
                DragGesture(minimumDistance: 4).onEnded { drag in
                    if drag.translation.height > 40 { model.showKeyboard = false }
                }
            )
            .accessibilityElement()
            .accessibilityLabel("Hide keyboard")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.showKeyboard = false }
    }
}
