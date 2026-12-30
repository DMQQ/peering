import Foundation

/// The Macs forgotten here that have not been told to unpair this phone, each with the public key that proves it is that Mac. Its pin is already gone.
public struct OwedUnpairs: Equatable, Sendable {
    public private(set) var keys: [String: Data]

    public init(keys: [String: Data] = [:]) {
        self.keys = keys
    }

    public mutating func owe(_ hostID: String, publicKey: Data) { keys[hostID] = publicKey }

    public mutating func clear(_ hostID: String) { keys[hostID] = nil }

    private static func slot(in defaults: UserDefaults) -> DefaultsSlot<[String: Data]> {
        DefaultsSlot(key: PreferenceKeys.owedUnpairs, defaults: defaults)
    }

    public static func load(from defaults: UserDefaults = .standard) -> OwedUnpairs {
        OwedUnpairs(keys: slot(in: defaults).load().value ?? [:])
    }

    public func save(to defaults: UserDefaults = .standard) {
        Self.slot(in: defaults).saveOrLog(keys)
    }

    /// The Macs to dial now: on this network, not already being told, and not tried in the last minute, so a Mac that refuses is not dialled at every Bonjour report.
    public func due(nearby: Set<String>, underWay: Set<String>, lastAttempts: [String: Date], now: Date) -> [String] {
        keys.keys.filter { hostID in
            guard nearby.contains(hostID), !underWay.contains(hostID) else { return false }
            guard let last = lastAttempts[hostID] else { return true }
            return now.timeIntervalSince(last) >= PushForgetPolicy.retryInterval
        }.sorted()
    }
}
