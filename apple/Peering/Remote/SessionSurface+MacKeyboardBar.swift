import SwiftUI

extension SessionSurface {
    /// Portrait draws the Mac keyboard as the tray's upper half, above the dock; landscape has no tray, so it stands alone at the bottom.
    var macKeyboardInTray: Bool { showsKeyboardBar && usesMacKeyboard && !deviceIsLandscape && !DeviceScene.isBookShaped }

    /// The keys go straight to the Mac, so there is no text field.
    var macKeyboardPanel: some View {
        VStack(spacing: 4) {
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
        .padding(.bottom, 6)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { keyboardBarTop = $0 }
    }

    /// The landscape keyboard, in the same glass as the portrait tray.
    var macKeyboardBar: some View {
        macKeyboardPanel
            .background { Color.clear.glassSurface(in: RoundedRectangle(cornerRadius: ChromeMetrics.panelCornerRadius, style: .continuous)) }
            .padding(.horizontal, ChromeMetrics.edgeInset)
            .padding(.bottom, 4)
    }

    /// About a third of a portrait screen for the keys; landscape gives the keys half, or they are too short to hit.
    private var macKeysHeight: CGFloat {
        let screenHeight = DeviceScene.window?.screen.bounds.height ?? 800
        return deviceIsLandscape ? screenHeight * 0.5 : screenHeight * 0.3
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
