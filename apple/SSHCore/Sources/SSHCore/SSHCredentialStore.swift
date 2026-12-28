import Foundation

/// An enum rather than a `password: String?` so key auth is a case: adding one needs no migration, and a password blob written by an older build decodes unchanged (a test pins that against a hand-written blob).
/// `Codable` here is not forward-compatible, which is fine because the Keychain entry is `ThisDeviceOnly`: no blob can arrive from another device.
public enum SSHCredential: Codable, Sendable, Equatable {
    case password(String)
    /// A key pair, both halves: the public half is what the user installs on the server.
    case key(SSHKeyPair)
}

/// One Keychain entry holding a dictionary (``ClientPinStore``'s shape), so "does this host have a saved password" is not a Keychain lookup per row.
public struct SSHCredentialStore: Sendable {
    public static let service = "pl.dmq.peering.ssh.credentials"
    static let account = "credentials"

    private let entries: SSHSecretDictionary<SSHCredential>

    public init(backend: SSHSecretBackend = KeychainSecretBackend()) {
        entries = SSHSecretDictionary(backend: backend, service: Self.service, account: Self.account)
    }

    /// Empty while the store cannot be read, which asks for the password again; the save that follows is refused, so what could not be read is kept.
    public func all() -> [String: SSHCredential] {
        entries.load() ?? [:]
    }

    public func credential(for hostID: UUID) -> SSHCredential? {
        all()[hostID.uuidString]
    }

    public func hasCredential(for hostID: UUID) -> Bool {
        credential(for: hostID) != nil
    }

    /// The return value matters: the caller tells the user "saved" or "you will be asked again" from it. `false` as well when the store could not be read.
    @discardableResult
    public func save(_ credential: SSHCredential, for hostID: UUID) -> Bool {
        entries.set(credential, for: hostID.uuidString)
    }

    @discardableResult
    public func remove(for hostID: UUID) -> Bool {
        entries.remove(hostID.uuidString)
    }

    @discardableResult
    public func removeAll() -> Bool {
        entries.removeAll()
    }
}
