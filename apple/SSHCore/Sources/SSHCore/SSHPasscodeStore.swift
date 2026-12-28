import Crypto
import Foundation
import RemoteCore

/// A random salt and the digest of the passcode under it, so equal passcodes on two servers do not share bytes.
public struct SSHPasscodeHash: Codable, Sendable, Equatable {
    public var salt: Data
    public var hash: Data

    public init(salt: Data, hash: Data) {
        self.salt = salt
        self.hash = hash
    }
}

/// One Keychain entry holding a dictionary, keyed by host id (``SSHCredentialStore``'s shape). Six digits is a million possibilities, so the salted SHA-256 is no defence against anyone who can read the blob; the Keychain ACL and `AfterFirstUnlockThisDeviceOnly` are the protection, and the digest keeps backups and dumps from handing over the number.
public struct SSHPasscodeStore: Sendable {
    public static let service = "pl.dmq.peering.ssh.passcodes"
    static let account = "passcodes"

    public static let length = 6

    /// What is stored for a server. `unreadable` is neither of the others: the passcode may well be there.
    public enum Presence: Sendable, Equatable {
        case stored
        case absent
        case unreadable
    }

    private let entries: SSHSecretDictionary<SSHPasscodeHash>

    public init(backend: SSHSecretBackend = KeychainSecretBackend()) {
        entries = SSHSecretDictionary(backend: backend, service: Self.service, account: Self.account)
    }

    public static func isValid(_ passcode: String) -> Bool {
        passcode.count == length && passcode.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// Empty while the store cannot be read, so no passcode verifies then; ``presence(for:)`` is what tells the two apart.
    public func all() -> [String: SSHPasscodeHash] {
        entries.load() ?? [:]
    }

    public func presence(for hostID: UUID) -> Presence {
        guard let passcodes = entries.load() else { return .unreadable }
        return passcodes[hostID.uuidString] == nil ? .absent : .stored
    }

    public func hash(for hostID: UUID) -> SSHPasscodeHash? {
        all()[hostID.uuidString]
    }

    public func hasPasscode(for hostID: UUID) -> Bool {
        hash(for: hostID) != nil
    }

    /// Returns whether it was written, which it is not while the store cannot be read; a locked server with nothing stored behind it cannot be opened, so the caller must not report success on `false`.
    @discardableResult
    public func set(_ passcode: String, for hostID: UUID) -> Bool {
        guard Self.isValid(passcode) else { return false }

        let salt = Self.freshSalt()
        return entries.set(SSHPasscodeHash(salt: salt, hash: Self.digest(passcode, salt: salt)), for: hostID.uuidString)
    }

    /// `false` for a server with none, so "nothing is stored" can never be a way through a lock.
    public func verify(_ passcode: String, for hostID: UUID) -> Bool {
        guard let stored = hash(for: hostID) else { return false }
        // Constant time: the rule for a secret comparison holds whether or not a caller can exploit breaking it.
        return ConstantTime.equals(Self.digest(passcode, salt: stored.salt), stored.hash)
    }

    @discardableResult
    public func remove(for hostID: UUID) -> Bool {
        entries.remove(hostID.uuidString)
    }

    @discardableResult
    public func removeAll() -> Bool {
        entries.removeAll()
    }

    private static func digest(_ passcode: String, salt: Data) -> Data {
        var hasher = SHA256()
        hasher.update(data: salt)
        hasher.update(data: Data(passcode.utf8))
        return Data(hasher.finalize())
    }

    private static func freshSalt() -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<16).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }
}
