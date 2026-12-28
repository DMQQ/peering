import Foundation
import os

let pinLog = Logger(subsystem: "pl.dmq.peering", category: "pins")

/// What a ``PinStore`` knows about one peer.
public enum PinLookup: Sendable, Equatable {
    case pinned(Data)
    case notPinned
    /// The store cannot be read, so the peer may be pinned or not. Whatever needed the answer is refused: treating this as `notPinned` starts a pairing over pins that may be intact.
    case unreadable
}

/// A presented key held against the pin on file for the peer that presented it.
public enum PinCheck: Sendable, Equatable {
    case matches
    case differs
    case notPinned
    case unreadable
}

/// The peers this device trusts, by ID, each with the public key it was paired with. The Mac keeps its phones in one and the phone its Macs in another (``ClientPinStore``).
///
/// Stored in the Keychain though the values are public: integrity is the point. These bytes decide who may drive a Mac, and a plist in the home directory is writable by anything running as the user.
///
/// A store that cannot be read (a locked Keychain, bytes that do not decode) is not an empty one. While it is ``isUnreadable`` it refuses to write, and every write reads first, so a pairing can never replace the pins it could not see. A second item holds the last good copy.
public final class PinStore: @unchecked Sendable {
    /// Guards every mutable property below.
    private let lock = NSLock()
    private let backing: any PinBacking
    private let alarm: PinStoreAlarm
    private var pins: [String: Data] = [:]
    private var failure: ReadFailure?
    /// Set under the lock when the store first turns unreadable, raised once the lock is released so a handler may call back in.
    private var alarmDue: ReadFailure?

    private enum ReadFailure {
        case keychain(Int32)
        case undecodable

        var status: Int32? {
            if case .keychain(let status) = self { return status }
            return nil
        }
    }

    public enum Unreadable: Sendable, Equatable {
        /// The Keychain refused to answer (locked, or another error): the pins may be intact.
        case keychainUnavailable
        /// Neither item decodes: nothing in them can be recovered by this build.
        case corrupt

        public var canBeReset: Bool { self == .corrupt }
    }

    /// The Mac's store of the phones it trusts, in the items every shipped host wrote. A new store each call: the host makes one per start of its server.
    public static func pairedPhones() -> PinStore {
        PinStore(backing: KeychainPinBacking.hostStandard)
    }

    /// Internal so nothing that ships can point a trust store at a file.
    init(backing: any PinBacking, alarm: PinStoreAlarm = .shared) {
        self.backing = backing
        self.alarm = alarm
        _ = locked { reload() }
    }

    public var peerIDs: [String] { readable { $0.keys.sorted() } }
    public var isEmpty: Bool { readable { $0.isEmpty } }

    /// True while the store cannot be read. Pins then look absent, which is not the same as the peer being unpaired.
    public var isUnreadable: Bool { unreadableState != nil }

    /// Why the store cannot be read, or `nil` while it can. Only ``Unreadable/corrupt`` is cured by ``resetCorrupt()``: a locked Keychain needs unlocking, not erasing.
    public var unreadableState: Unreadable? {
        locked {
            retryIfUnreadable()
            switch failure {
            case nil: return nil
            case .keychain?: return .keychainUnavailable
            case .undecodable?: return .corrupt
            }
        }
    }

    /// A pin read before the store turned unreadable is still answered from memory.
    public func lookup(_ peerID: String) -> PinLookup {
        locked {
            retryIfUnreadable()
            if let pin = pins[peerID] { return .pinned(pin) }
            return failure == nil ? .notPinned : .unreadable
        }
    }

    public func pin(for peerID: String) -> Data? { readable { $0[peerID] } }

    /// Constant-time: the peer controls the presented key.
    public func check(_ peerID: String, presenting publicKey: Data) -> PinCheck {
        switch lookup(peerID) {
        case .pinned(let pin): SPKI.matches(pin, publicKey) ? .matches : .differs
        case .notPinned: .notPinned
        case .unreadable: .unreadable
        }
    }

    /// For a TLS verify block, which knows the presented key but not the claimed ID.
    public func contains(publicKey: Data) -> Bool {
        readable { $0.values.contains { SPKI.matches($0, publicKey) } }
    }

    /// - Returns: `false` if the store could not be read or written, in which case the caller must not report a
    ///   successful pairing: the next connection would fail or ask to pair again.
    @discardableResult
    public func record(peerID: String, publicKey: Data) -> Bool {
        change { $0[peerID] = publicKey }
    }

    /// A failed removal leaves the peer pinned.
    @discardableResult
    public func remove(peerID: String) -> Bool {
        change { $0.removeValue(forKey: peerID) }
    }

    /// The person's own "forget every device", so it also clears a corrupt store: there is no pin in one for a removal to spare. A locked Keychain still refuses.
    @discardableResult
    public func removeAll() -> Bool {
        change { $0.removeAll() } || resetCorrupt()
    }

    /// Deletes the primary and backup items so the person can pair again. Refuses unless the store is corrupt, so no readable pin is ever erased by it.
    /// - Returns: `true` when the store is readable and empty afterwards.
    @discardableResult
    public func resetCorrupt() -> Bool {
        locked {
            if failure != nil { _ = reload() }
            guard case .undecodable? = failure else { return false }
            let primaryGone = backing.delete(.primary)
            let backupGone = backing.delete(.backup)
            guard primaryGone, backupGone else {
                pinLog.error("could not delete the corrupt pins")
                return false
            }
            pins = [:]
            return reload()
        }
    }

    /// Runs `body` under the lock and raises the alarm it asked for after the lock is released.
    private func locked<T>(_ body: () -> T) -> T {
        let (result, due) = lock.withLock { () -> (T, ReadFailure?) in
            let result = body()
            defer { alarmDue = nil }
            return (result, alarmDue)
        }
        if let due { alarm.raise(status: due.status) }
        return result
    }

    private func readable<T>(_ body: ([String: Data]) -> T) -> T {
        locked {
            retryIfUnreadable()
            return body(pins)
        }
    }

    private func retryIfUnreadable() {
        if failure != nil { _ = reload() }
    }

    /// Reads the store afresh before applying the change, so what another store wrote, or what a failed launch read missed, is never overwritten from a stale copy.
    private func change(_ edit: (inout [String: Data]) -> Void) -> Bool {
        locked {
            guard reload() else {
                pinLog.error("the pin store cannot be read; refusing to change it")
                return false
            }
            var next = pins
            edit(&next)
            guard let data = try? JSONEncoder().encode(next), backing.write(data, to: .primary) else {
                pinLog.error("could not store pins")
                return false
            }
            pins = next
            // Best effort: losing the backup costs nothing the primary does not already hold.
            if !backing.write(data, to: .backup) { pinLog.error("could not store the pin backup") }
            return true
        }
    }

    /// - Returns: `false` when the store could not be read; the in-memory pins are then left as they were.
    private func reload() -> Bool {
        switch Self.load(backing) {
        case .pins(let loaded):
            pins = loaded
            failure = nil
            return true
        case .absent:
            failure = nil
            return true
        case .unreadable(let cause):
            if failure == nil { alarmDue = cause }
            failure = cause
            return false
        }
    }

    private enum Loaded { case pins([String: Data]), absent, unreadable(ReadFailure) }

    /// Bytes that exist but will not decode are not an empty store: treating them as one would let the next pairing overwrite them.
    private static func load(_ backing: any PinBacking) -> Loaded {
        var primaryUndecodable = false
        switch backing.read(.primary) {
        case .unreadable(let status):
            return .unreadable(.keychain(status))
        case .value(let data):
            if let decoded = decode(data) { return .pins(decoded) }
            pinLog.error("the pin store could not be decoded; trying the backup")
            primaryUndecodable = true
        case .absent:
            break
        }
        switch backing.read(.backup) {
        case .unreadable(let status):
            return .unreadable(.keychain(status))
        case .value(let data):
            guard let decoded = decode(data) else { return .unreadable(.undecodable) }
            pinLog.error("pins restored from the backup item")
            return .pins(decoded)
        case .absent:
            return primaryUndecodable ? .unreadable(.undecodable) : .absent
        }
    }

    private static func decode(_ data: Data) -> [String: Data]? {
        try? JSONDecoder().decode([String: Data].self, from: data)
    }
}
