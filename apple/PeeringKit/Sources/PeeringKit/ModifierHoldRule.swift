/// A modifier key on the phone works both ways a Mac's does: tap it to latch it for the next key, or hold it with one finger while another finger presses keys, and it lets go with the finger.
public enum ModifierHoldRule {
    /// Mac virtual keycodes of Command, Shift, Option, Control and their right-hand twins, Caps Lock and Fn.
    public static func isModifierKey(_ keyCode: UInt16) -> Bool {
        (54...63).contains(keyCode)
    }

    /// Whether lifting the finger should release the modifier.
    /// A tap toggles the latch; a hold that pressed other keys is a combo and lets go, unless the key was latched before the finger came down.
    public static func releasesOnLift(wasLatchedAtPress: Bool, keysPressedWhileHeld: Bool) -> Bool {
        if wasLatchedAtPress { return !keysPressedWhileHeld }
        return keysPressedWhileHeld
    }
}
