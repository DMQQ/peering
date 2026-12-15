import Foundation

/// The digits typed so far and which box the next keystroke lands in, for a code entered one box at a time.
public struct PairingCodeEditing: Equatable, Sendable {
    public static let count = 6

    public private(set) var digits: [Character]
    public private(set) var selected: Int

    public init(text: String = "", selected: Int? = nil) {
        digits = Array(text.filter(\.isNumber).prefix(Self.count))
        self.selected = min(selected ?? digits.count, digits.count, Self.count - 1)
    }

    public var text: String { String(digits) }

    public mutating func select(_ index: Int) {
        selected = min(index, digits.count, Self.count - 1)
    }

    /// Removes the digit in the selected box, or the last one when the selection is the empty box after them. The selection stays on the box just cleared, so the next digit fills that gap.
    public mutating func deleteBackward() {
        guard !digits.isEmpty else { return }
        let index = min(selected, digits.count - 1)
        digits.remove(at: index)
        selected = min(index, digits.count)
    }

    public mutating func type(_ digit: Character) {
        guard digit.isNumber else { return }
        if selected < digits.count { digits[selected] = digit } else { digits.append(digit) }
        digits = Array(digits.prefix(Self.count))
        selected = min(selected + 1, Self.count - 1, digits.count)
    }

    /// A whole code at once, from a paste or the one-time-code suggestion, replaces everything.
    public mutating func replace(with code: String) {
        digits = Array(code.filter(\.isNumber).prefix(Self.count))
        selected = min(digits.count, Self.count - 1)
    }
}
