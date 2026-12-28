import Foundation
import RemoteCore
import Security

/// Pin storage that answers as told, since a Keychain cannot be made to misbehave on cue.
public final class InMemoryPinBacking: PinBacking, @unchecked Sendable {
    /// Guards every property below.
    private let lock = NSLock()
    private var items: [PinSlot: Data] = [:]
    private var unreadable: [PinSlot: OSStatus] = [:]
    private var refusedWrites: Set<PinSlot> = []
    private var refusesDeletes = false

    public static let bothSlots: Set<PinSlot> = [.primary, .backup]

    public init(primary: Data? = nil, backup: Data? = nil) {
        items[.primary] = primary
        items[.backup] = backup
    }

    public func read(_ slot: PinSlot) -> PinRead {
        lock.withLock {
            if let status = unreadable[slot] { return .unreadable(status) }
            return items[slot].map(PinRead.value) ?? .absent
        }
    }

    public func write(_ data: Data, to slot: PinSlot) -> Bool {
        lock.withLock {
            guard unreadable[slot] == nil, !refusedWrites.contains(slot) else { return false }
            items[slot] = data
            return true
        }
    }

    public func delete(_ slot: PinSlot) -> Bool {
        lock.withLock {
            guard unreadable[slot] == nil, !refusesDeletes else { return false }
            items[slot] = nil
            return true
        }
    }

    /// A locked Keychain: reads answer `unreadable`, writes and deletes fail.
    public func lockKeychain(_ slots: Set<PinSlot> = bothSlots, status: OSStatus = errSecInteractionNotAllowed) {
        lock.withLock { for slot in slots { unreadable[slot] = status } }
    }

    public func unlockKeychain() { lock.withLock { unreadable = [:] } }

    public func refuseWrites(to slots: Set<PinSlot> = bothSlots) { lock.withLock { refusedWrites = slots } }
    public func acceptWrites() { lock.withLock { refusedWrites = [] } }
    public func refuseDeletes() { lock.withLock { refusesDeletes = true } }

    /// The bytes in a slot, whatever the lock says: what a test looks at to see that nothing was overwritten.
    public func stored(_ slot: PinSlot) -> Data? { lock.withLock { items[slot] } }

    /// Puts `data` in a slot behind the store's back, or empties it with `nil`.
    public func store(_ data: Data?, in slot: PinSlot) { lock.withLock { items[slot] = data } }
}
