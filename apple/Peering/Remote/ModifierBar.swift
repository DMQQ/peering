import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

/// Tap a modifier to latch it for the next key, or hold it with one finger while another presses keys; see ``ModifierHoldRule``. Each press posts a real modifier press and release; see ``SessionModel/toggleModifier(_:keyCode:)`` for why flag bits on the next keystroke are not equivalent.
struct ModifierBar: View {
    @Environment(SessionModel.self) private var model
    var large = false

    private struct ModifierKey {
        let symbol: String
        let name: String
        let bit: Modifiers
        let code: UInt16
    }

    /// Left-hand virtual keycodes: the protocol collapses left and right into one bit, so the Mac cannot observe which side is pressed.
    private static let macKeys = [
        ModifierKey(symbol: "⌘", name: String(localized: "command"), bit: .command, code: MacKeyCode.command),
        ModifierKey(symbol: "⇧", name: String(localized: "shift"), bit: .shift, code: MacKeyCode.shift),
        ModifierKey(symbol: "⌥", name: String(localized: "option"), bit: .option, code: MacKeyCode.option),
        ModifierKey(symbol: "⌃", name: String(localized: "control"), bit: .control, code: MacKeyCode.control),
    ]

    /// A Windows host reads Command as Ctrl and Option as Alt, and Control is the same key as Ctrl, so it has no button of its own.
    private static let windowsKeys = [
        ModifierKey(symbol: "Ctrl", name: "", bit: .command, code: MacKeyCode.command),
        ModifierKey(symbol: "Shift", name: "", bit: .shift, code: MacKeyCode.shift),
        ModifierKey(symbol: "Alt", name: "", bit: .option, code: MacKeyCode.option),
    ]

    private var keys: [ModifierKey] {
        model.hostPlatform == .windows ? Self.windowsKeys : Self.macKeys
    }

    var body: some View {
        HStack(spacing: large ? 8 : 6) {
            ForEach(keys, id: \.code) { key in
                ModifierKeyCap(symbol: key.symbol, name: key.name, isLatched: model.latchedModifiers.contains(key.bit), large: large) {
                    model.latchedModifiers.contains(key.bit)
                } press: {
                    model.toggleModifier(key.bit, keyCode: key.code)
                } keyPresses: {
                    model.nonModifierKeyPresses
                }
            }
        }
    }
}

#if DEBUG
#Preview("Modifier bar, nothing latched", traits: .sizeThatFitsLayout) {
    ModifierBar()
        .previewEnvironment(.connected(.lan))
        .padding()
        .background(ColorPalette.backdrop)
}

#Preview("Modifier bar, large", traits: .sizeThatFitsLayout) {
    ModifierBar(large: true)
        .previewEnvironment(.connected(.lan))
        .padding()
        .background(ColorPalette.backdrop)
}
#endif
