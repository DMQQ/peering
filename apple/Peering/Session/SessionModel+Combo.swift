import PeeringKit
import RemoteCore

extension SessionModel {
    /// Finishes a combo from the next-key picker: the key goes with every latched modifier, and the modifiers are let go after it, as fingers would be.
    func sendCombo(keyCode: UInt16) {
        let latched = latchedModifiers
        press(keyCode: keyCode)
        for held in Modifiers.heldKeys where latched.contains(held.modifier) {
            toggleModifier(held.modifier, keyCode: held.keyCode)
        }
    }
}
