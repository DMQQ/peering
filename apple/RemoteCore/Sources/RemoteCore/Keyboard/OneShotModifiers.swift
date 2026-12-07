/// How the on-screen Mac keyboard's modifiers behave, as on an iPad's hardware keyboard with Sticky Keys: a tap applies the modifier to the next key only, a second tap locks it until a third, and holding it with one finger applies it to every key the other fingers press until it is lifted.
/// It never sends anything itself; it says which modifiers to press or release, and the caller toggles them on the Mac.
public struct OneShotModifiers: Sendable {
    public private(set) var held: Modifiers = []
    public private(set) var locked: Modifiers = []
    private var releaseOnLift: Modifiers = []
    private var usedWhileHeld: Modifiers = []

    public init() {}

    /// A finger came down on a modifier. True when the modifier should be pressed now.
    public mutating func fingerDown(_ modifier: Modifiers, latched: Modifiers) -> Bool {
        held.insert(modifier)
        usedWhileHeld.remove(modifier)
        releaseOnLift.remove(modifier)
        guard latched.contains(modifier) else { return true }
        if locked.contains(modifier) {
            locked.remove(modifier)
            releaseOnLift.insert(modifier)
        } else {
            locked.insert(modifier)
        }
        return false
    }

    /// The finger lifted. True when the modifier should be released now: it was held for a combo, or this was the tap that unlocks it.
    public mutating func fingerUp(_ modifier: Modifiers) -> Bool {
        held.remove(modifier)
        defer {
            usedWhileHeld.remove(modifier)
            releaseOnLift.remove(modifier)
        }
        if releaseOnLift.contains(modifier) { return true }
        guard usedWhileHeld.contains(modifier) else { return false }
        locked.remove(modifier)
        return true
    }

    /// A non-modifier key was pressed. Returns the latched modifiers to release: the one-shot ones, not those a finger is still holding or a double tap locked.
    public mutating func keyPressed(latched: Modifiers) -> Modifiers {
        usedWhileHeld.formUnion(held)
        return latched.subtracting(held).subtracting(locked)
    }
}
