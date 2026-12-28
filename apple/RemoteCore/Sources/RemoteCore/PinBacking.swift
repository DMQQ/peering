import Foundation
import Security

/// What a read of one pin item found. `absent` is the ordinary first run; `unreadable` means the item may well exist but cannot be reached now, as with a locked Keychain at login, and its contents must not be overwritten.
public enum PinRead: Sendable, Equatable {
    case value(Data)
    case absent
    case unreadable(OSStatus)
}

public enum PinSlot: Sendable, Hashable {
    case primary
    case backup
}

/// Where ``PinStore`` keeps its bytes. The seam exists for the store's failure rules, which a real Keychain cannot be made to exercise on cue.
public protocol PinBacking: Sendable {
    func read(_ slot: PinSlot) -> PinRead
    /// Whether the bytes are now stored. `false` is a failure the caller must not ignore.
    func write(_ data: Data, to slot: PinSlot) -> Bool
    /// - Returns: `true` when the item is gone afterwards, including when it was never there.
    func delete(_ slot: PinSlot) -> Bool
}
