import Foundation
import os

/// The phone's ``PinStore``: the Macs it has paired with, keyed by the Mac's `serverID`, in the items every shipped phone wrote.
///
/// On iOS the item is `…ThisDeviceOnly`: a pin restored onto a different device would hand this device's trust to whoever restored the backup.
public final class ClientPinStore: Sendable {
    public typealias Unreadable = PinStore.Unreadable

    public static let standard = ClientPinStore(backing: KeychainPinBacking.phoneStandard)

    private let store: PinStore
    private let noticeTaken = OSAllocatedUnfairLock(initialState: false)

    init(backing: any PinBacking, alarm: PinStoreAlarm = .shared) {
        store = PinStore(backing: backing, alarm: alarm)
    }

    /// One Mac's pin, held in memory only: for telling a Mac already forgotten here that it is.
    public static func holding(hostID: String, publicKey: Data) -> ClientPinStore {
        let store = ClientPinStore(backing: MemoryPinBacking())
        store.record(hostID: hostID, publicKey: publicKey)
        return store
    }

    public var hostIDs: [String] { store.peerIDs }
    public var isEmpty: Bool { store.isEmpty }
    public var isUnreadable: Bool { store.isUnreadable }
    public var unreadableState: Unreadable? { store.unreadableState }

    public func lookup(_ hostID: String) -> PinLookup { store.lookup(hostID) }
    public func pin(for hostID: String) -> Data? { store.pin(for: hostID) }

    /// Once per launch, so the user is told when pins could not be read and not on every connection attempt.
    public func takeUnreadableNotice() -> Bool {
        guard store.isUnreadable else { return false }
        return noticeTaken.withLock { taken in
            defer { taken = true }
            return !taken
        }
    }

    @discardableResult
    public func record(hostID: String, publicKey: Data) -> Bool { store.record(peerID: hostID, publicKey: publicKey) }

    @discardableResult
    public func remove(hostID: String) -> Bool { store.remove(peerID: hostID) }

    @discardableResult
    public func removeAll() -> Bool { store.removeAll() }

    @discardableResult
    public func resetCorrupt() -> Bool { store.resetCorrupt() }
}
