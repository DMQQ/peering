import PeeringKit
import RemoteCore

extension SessionModel {
    private static let modifierKeyCodes: [(Modifiers, UInt16)] = [(.command, 55), (.shift, 56), (.option, 58), (.control, 59)]

    /// Finishes a combo from the next-key picker: the key goes with every latched modifier, and the modifiers are let go after it, as fingers would be.
    func sendCombo(keyCode: UInt16) {
        let modifiers = latchedModifiers
        send(.keyDown(keyCode: keyCode, modifiers: modifiers))
        send(.keyUp(keyCode: keyCode, modifiers: modifiers))
        for (bit, code) in Self.modifierKeyCodes where modifiers.contains(bit) {
            toggleModifier(bit, keyCode: code)
        }
    }
}
