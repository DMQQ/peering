import PeeringKit
import SwiftUI
import UIKit

/// One modifier key: latches on touch down, and on lift lets go or stays latched by ``ModifierHoldRule``. A drag gesture, not a Button, so the key is down while the finger is and another finger can press keys meanwhile.
struct ModifierKeyCap: View {
    let symbol: String
    let name: String
    let isLatched: Bool
    let large: Bool
    let readLatched: () -> Bool
    let press: () -> Void
    let keyPresses: () -> Int

    @State private var heldSince: (wasLatched: Bool, keyPresses: Int)?
    /// Drives the press look on its own: a gesture cancelled by the panel re-laying out never calls `onEnded`, and a cap scaled by `heldSince` then stayed pressed until the next touch.
    @GestureState private var isPressed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        VStack(spacing: 0) {
            Text(symbol).font(.system(size: name.isEmpty ? 17 : 16, weight: .medium))
            if !name.isEmpty {
                Text(name).font(.system(size: 9, weight: .medium)).opacity(0.7)
            }
        }
        .frame(minWidth: large ? nil : 28, idealWidth: large ? nil : 38, maxWidth: large ? .infinity : 38, minHeight: large ? 44 : 34, maxHeight: large ? 44 : 34)
        .foregroundStyle(isLatched ? ColorPalette.ink : Color.primary)
        .background(isLatched ? ColorPalette.selectedFill : Color.clear, in: shape)
        .glassSurface(in: shape, interactive: true)
        .scaleEffect(isPressed ? 0.92 : 1)
        .animation(.easeOut(duration: 0.1), value: isPressed)
        .contentShape(shape)
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($isPressed) { _, pressed, _ in pressed = true }
                .onChanged { _ in fingerDown() }
                .onEnded { _ in fingerUp() }
        )
        .accessibilityElement()
        .accessibilityLabel(name.isEmpty ? symbol : name)
        .accessibilityAddTraits(isLatched ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { press() }
    }

    private func fingerDown() {
        guard heldSince == nil else { return }
        let wasLatched = readLatched()
        heldSince = (wasLatched, keyPresses())
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if !wasLatched { press() }
    }

    private func fingerUp() {
        guard let held = heldSince else { return }
        heldSince = nil
        let pressedOthers = keyPresses() > held.keyPresses
        guard ModifierHoldRule.releasesOnLift(wasLatchedAtPress: held.wasLatched, keysPressedWhileHeld: pressedOthers) else { return }
        if readLatched() { press() }
    }
}

#if DEBUG
#Preview("Modifier keys, unlatched and latched", traits: .sizeThatFitsLayout) {
    HStack(spacing: 6) {
        ModifierKeyCap(symbol: "⌘", name: "command", isLatched: false, large: false, readLatched: { false }, press: {}, keyPresses: { 0 })
        ModifierKeyCap(symbol: "⇧", name: "shift", isLatched: true, large: false, readLatched: { true }, press: {}, keyPresses: { 0 })
        ModifierKeyCap(symbol: "Ctrl", name: "", isLatched: false, large: false, readLatched: { false }, press: {}, keyPresses: { 0 })
    }
    .padding()
    .background(ColorPalette.backdrop)
}

#Preview("Modifier key, large", traits: .sizeThatFitsLayout) {
    ModifierKeyCap(symbol: "⌥", name: "option", isLatched: true, large: true, readLatched: { true }, press: {}, keyPresses: { 0 })
        .frame(width: 180)
        .padding()
        .background(ColorPalette.backdrop)
}
#endif
