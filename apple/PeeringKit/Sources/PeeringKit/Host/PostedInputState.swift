import RemoteCore

/// What the Mac has been told is down and not yet told is up: buttons, keys and modifiers. It decides which releases may go out, because a release with no press is input that a view under the pointer acts on.
///
/// Pure. The caller holds its own lock around each call and posts outside it.
public struct PostedInputState: Sendable, Equatable {
    private struct KeyDown: Sendable, Equatable {
        let code: UInt16
        /// The modifiers this key's presses turned on themselves, so its key-up releases those and not one the client latched.
        var engaged: Modifiers
    }

    /// A modifier stays down until it is released explicitly, whether the phone latched it or a chord engaged it.
    public private(set) var modifiers: Modifiers = []
    /// In press order. A lost mouse-up leaves a button down, and the next physical click then completes the client's drag.
    private var buttons: [MouseButton] = []
    /// In press order, one entry per key that is down.
    private var keys: [KeyDown] = []

    public init() {}

    public var newestButton: MouseButton? { buttons.last }

    public mutating func press(_ button: MouseButton) {
        if !buttons.contains(button) { buttons.append(button) }
    }

    /// False for a button that is not down, whose release must not be posted.
    public mutating func release(_ button: MouseButton) -> Bool {
        guard let index = buttons.firstIndex(of: button) else { return false }
        buttons.remove(at: index)
        return true
    }

    /// Whether it changed anything: a modifier already where it is asked to be posts nothing.
    public mutating func setModifier(_ bit: Modifiers, down: Bool) -> Bool {
        guard modifiers.contains(bit) != down else { return false }
        if down { modifiers.insert(bit) } else { modifiers.remove(bit) }
        return true
    }

    /// `engaged` is what this press turned on itself. A repeat adds to what the first press engaged: replacing it left those modifiers with no key-up to release them.
    public mutating func keyDown(_ code: UInt16, engaging engaged: Modifiers) {
        if let index = keys.firstIndex(where: { $0.code == code }) {
            keys[index].engaged.formUnion(engaged)
        } else {
            keys.append(KeyDown(code: code, engaged: engaged))
        }
    }

    /// The modifiers to release after the key, empty for a key pressed alone. Nil for a key that is not down, whose key-up must not be posted.
    public mutating func keyUp(_ code: UInt16) -> Modifiers? {
        guard let index = keys.firstIndex(where: { $0.code == code }) else { return nil }
        return keys.remove(at: index).engaged
    }

    /// Every key and button still down, newest first, forgotten here for the caller to release. Modifiers stay recorded: each is let go through ``setModifier(_:down:)``, so its release carries the state after it.
    public mutating func takeKeysAndButtons() -> (keys: [UInt16], buttons: [MouseButton]) {
        defer {
            keys.removeAll()
            buttons.removeAll()
        }
        return (keys.reversed().map(\.code), buttons.reversed())
    }
}
