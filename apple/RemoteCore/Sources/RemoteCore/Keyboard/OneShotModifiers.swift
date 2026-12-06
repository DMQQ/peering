/// How the on-screen Mac keyboard's modifiers behave, as on a Mac with Sticky Keys: a tap applies the modifier to the next key only, holding it with one finger applies it to every key the other fingers press until it is lifted, and tapping a latched one takes it off.
/// It never sends anything itself; it says which modifiers to press or release, and the caller toggles them on the Mac.
public struct OneShotModifiers: Sendable {
    public private(set) var held: Modifiers = []
    private var latchedAtFingerDown: Modifiers = []
    private var usedWhileHeld: Modifiers = []

    public init() {}

    /// A finger came down on a modifier. True when the modifier should be pressed now.
    public mutating func fingerDown(_ modifier: Modifiers, latched: Modifiers) -> Bool {
        held.insert(modifier)
        usedWhileHeld.remove(modifier)
        if latched.contains(modifier) {
            latchedAtFingerDown.insert(modifier)
            return false
        }
        latchedAtFingerDown.remove(modifier)
        return true
    }

    /// The finger lifted. True when the modifier should be released now: it was held for a combo, or it was latched already and this was the tap that takes it off.
    public mutating func fingerUp(_ modifier: Modifiers) -> Bool {
        held.remove(modifier)
        defer {
            usedWhileHeld.remove(modifier)
            latchedAtFingerDown.remove(modifier)
        }
        return usedWhileHeld.contains(modifier) || latchedAtFingerDown.contains(modifier)
    }

    /// A non-modifier key was pressed. Returns the latched modifiers to release: the one-shot ones, not those a finger is still holding.
    public mutating func keyPressed(latched: Modifiers) -> Modifiers {
        usedWhileHeld.formUnion(held)
        return latched.subtracting(held)
    }
}
