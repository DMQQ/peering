import Foundation

/// Virtual key codes the Mac assigns to keys sent by name. The same on every Mac layout.
public enum MacKeyCode {
    public static let returnKey: UInt16 = 36
    public static let delete: UInt16 = 51
    public static let v: UInt16 = 9
    public static let command: UInt16 = 55
    public static let shift: UInt16 = 56
    public static let option: UInt16 = 58
    public static let control: UInt16 = 59
    public static let c: UInt16 = 8
    public static let q: UInt16 = 12
    public static let x: UInt16 = 7
    public static let z: UInt16 = 6
    public static let tab: UInt16 = 48
    public static let escape: UInt16 = 53
    public static let f4: UInt16 = 118
    public static let home: UInt16 = 115
    public static let end: UInt16 = 119
    public static let pageUp: UInt16 = 116
    public static let pageDown: UInt16 = 121
    public static let left: UInt16 = 123
    public static let right: UInt16 = 124
    public static let down: UInt16 = 125
    public static let up: UInt16 = 126
}

extension Modifiers {
    /// Each modifier with the key that holds it down on the Mac.
    public static let heldKeys: [(modifier: Modifiers, keyCode: UInt16)] = [
        (.command, MacKeyCode.command),
        (.shift, MacKeyCode.shift),
        (.option, MacKeyCode.option),
        (.control, MacKeyCode.control),
    ]

    /// The key-ups that let go of every modifier in this set, in the fixed order of ``heldKeys``.
    public var releases: [RemoteCommand] {
        Self.heldKeys.filter { contains($0.modifier) }.map { .keyUp(keyCode: $0.keyCode, modifiers: []) }
    }
}

/// One tap of a key: a down and an up carrying the same modifiers. Never coalesced, since a dropped release leaves the Mac holding the key.
public struct KeyTap: Sendable, Equatable {
    public let keyCode: UInt16
    public let modifiers: Modifiers

    /// The latch is folded in, not left to the Mac: it holds a latched modifier as a real key-down, so an event that does not repeat it in its own flags tells the Mac the modifier is not held.
    public init(keyCode: UInt16, modifiers: Modifiers = [], latched: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers.union(latched)
    }

    /// Exactly these modifiers, whatever is latched. Only for a key whose meaning a latched modifier would change, such as the paste after a clipboard push.
    public static func exactly(keyCode: UInt16, modifiers: Modifiers) -> KeyTap {
        KeyTap(keyCode: keyCode, modifiers: modifiers, latched: [])
    }

    public var commands: [RemoteCommand] {
        [.keyDown(keyCode: keyCode, modifiers: modifiers), .keyUp(keyCode: keyCode, modifiers: modifiers)]
    }
}
