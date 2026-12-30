import Foundation

/// The Mac a relaunch, a widget tap or "reconnect" goes back to. Its ID and name are read and written only here, as
/// one record, so a write cannot leave one Mac's ID beside another Mac's name.
public struct LastMacStore {
    public struct LastMac: Equatable, Sendable {
        public let hostID: String?
        public let name: String?
    }

    static let hostIDKey = "Peering.lastHostID"
    static let nameKey = "Peering.lastHostName"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Nil when no Mac has been dialled, or only a Mac by address whose ID the handshake has not given yet and with no name.
    public var lastMac: LastMac? {
        let hostID = defaults.string(forKey: Self.hostIDKey).flatMap { $0.isEmpty ? nil : $0 }
        let name = defaults.string(forKey: Self.nameKey).flatMap { $0.isEmpty ? nil : $0 }
        guard hostID != nil || name != nil else { return nil }
        return LastMac(hostID: hostID, name: name)
    }

    /// At a dial: the name the target is known by, and the ID as the dial's record says.
    public func recordDial(name: String, lastMacID: DialRecord.LastMacID) {
        defaults.set(name, forKey: Self.nameKey)
        switch lastMacID {
        case .remember(let hostID): defaults.set(hostID, forKey: Self.hostIDKey)
        case .forget: defaults.removeObject(forKey: Self.hostIDKey)
        }
    }

    /// At the handshake, from the Mac itself: both at once.
    public func recordHandshake(hostID: String, name: String) {
        defaults.set(hostID, forKey: Self.hostIDKey)
        defaults.set(name, forKey: Self.nameKey)
    }

    func forget(_ hostID: String) {
        guard lastMac?.hostID == hostID else { return }
        defaults.removeObject(forKey: Self.hostIDKey)
        defaults.removeObject(forKey: Self.nameKey)
    }

    /// A rename of the Mac on screen, whose ID is already recorded.
    public func recordName(_ name: String) {
        defaults.set(name, forKey: Self.nameKey)
    }
}
