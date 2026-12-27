import Foundation

/// Whose stream choices are in force. A phone's choices are its own for as long as it is connected to the server it made them under, and are never stored, so the defaults come back when it leaves or that server stops.
///
/// Pure. `Format` is whatever the host captures at: its size and frame rate.
public struct StreamPreferenceOwnership<Format: Sendable & Equatable>: Sendable, Equatable {
    /// The server is part of who owns: the same phone under the next server is a new owner, and the goodbye of its old session, which arrives late, is not its own.
    public struct Owner: Sendable, Equatable {
        public let key: Data
        public let server: UInt64

        public init(key: Data, server: UInt64) {
            self.key = key
            self.server = server
        }
    }

    public let defaults: Format
    public private(set) var format: Format
    public private(set) var owner: Owner?

    public init(defaults: Format) {
        self.defaults = defaults
        format = defaults
    }

    /// The last phone to choose owns, whatever it chose. Returns whether the format in force changed.
    public mutating func phone(_ key: Data?, of server: UInt64, chose wanted: Format) -> Bool {
        owner = key.map { Owner(key: $0, server: server) }
        guard wanted != format else { return false }
        format = wanted
        return true
    }

    /// True when the choices were this phone's under this server and the defaults are back in force.
    public mutating func phoneLeft(_ key: Data?, of server: UInt64) -> Bool {
        guard let owner, owner.key == key, owner.server == server else { return false }
        return giveBack()
    }

    /// True when a phone's choices were in force and the defaults are back.
    public mutating func serverStopped() -> Bool {
        guard owner != nil else { return false }
        return giveBack()
    }

    private mutating func giveBack() -> Bool {
        owner = nil
        format = defaults
        return true
    }
}
