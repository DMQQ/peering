import Foundation

/// Where a Mac's login password is kept. The app's backing is ``KeychainMacPasswordBacking``; tests use a dictionary.
public protocol MacPasswordBacking: Sendable {
    func save(_ secret: Data, account: String) throws
    /// Reading may ask for Face ID or Touch ID, with `reason` shown in the prompt.
    func read(account: String, reason: String) throws -> Data?
    func contains(account: String) -> Bool
    func delete(account: String) throws
}

public enum MacPasswordStoreError: Error, Equatable, Sendable {
    case keychain(OSStatus)
    case unreadable
}

/// One password per paired Mac, keyed by its host ID.
public struct MacPasswordStore: Sendable {
    private let backing: MacPasswordBacking

    public init(backing: MacPasswordBacking = KeychainMacPasswordBacking()) {
        self.backing = backing
    }

    public func save(_ password: String, hostID: String) throws {
        try backing.save(Data(password.utf8), account: Self.account(hostID))
    }

    public func password(hostID: String, reason: String) throws -> String? {
        guard let data = try backing.read(account: Self.account(hostID), reason: reason) else { return nil }
        guard let password = String(data: data, encoding: .utf8) else { throw MacPasswordStoreError.unreadable }
        return password
    }

    public func hasPassword(hostID: String) -> Bool {
        backing.contains(account: Self.account(hostID))
    }

    public func forget(hostID: String) throws {
        try backing.delete(account: Self.account(hostID))
    }

    static func account(_ hostID: String) -> String { "mac-password.\(hostID)" }
}
