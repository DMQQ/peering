import Foundation

public struct KnownHost: Codable, Sendable, Equatable {
    public let hostname: String
    public let port: Int
    /// The key type (`ssh-ed25519`, ...), stored so the prompt can name it: a different type than last time is not visible from the fingerprint alone.
    public let algorithm: String
    public let publicKey: Data
    public let firstSeen: Date

    public var fingerprint: String { SSHFingerprint.string(of: publicKey) }
}

/// Kept in the Keychain for integrity, not secrecy: a host key that anything able to write a plist could rewrite would make the check theatre.
public struct SSHKnownHosts: Sendable {
    public static let service = "pl.dmq.peering.ssh.knownhosts"
    static let account = "known-hosts"

    public enum Decision: Equatable {
        case unknown
        case match(KnownHost)
        case changed(KnownHost)
        /// The store cannot be read, so the host may be pinned or not. Never `unknown`: a first-sight prompt would offer a changed key for acceptance.
        case unreadable
    }

    private let entries: SSHSecretDictionary<KnownHost>

    public init(backend: SSHSecretBackend = KeychainSecretBackend()) {
        entries = SSHSecretDictionary(backend: backend, service: Self.service, account: Self.account)
    }

    /// Empty while the store cannot be read; ``decision(for:publicKey:)`` is what tells the two apart.
    public func all() -> [String: KnownHost] {
        entries.load() ?? [:]
    }

    public func host(for endpoint: SSHEndpoint) -> KnownHost? {
        all()[endpoint.key]
    }

    public func decision(for endpoint: SSHEndpoint, publicKey: Data) -> Decision {
        guard let hosts = entries.load() else { return .unreadable }
        guard let existing = hosts[endpoint.key] else { return .unknown }
        // Compared byte for byte: the value is public, so constant time is not the point, exactness is.
        return existing.publicKey == publicKey ? .match(existing) : .changed(existing)
    }

    /// Replacing is only reached through the first-sight path: a changed key refuses the connection, so an entry is overwritten only after the user forgets it.
    /// - Returns: `false` when the store could not be read or written, and nothing was recorded.
    @discardableResult
    public func record(
        endpoint: SSHEndpoint,
        algorithm: String,
        publicKey: Data,
        now: Date = Date()
    ) -> Bool {
        let host = KnownHost(
            hostname: endpoint.hostname.lowercased(),
            port: endpoint.port,
            algorithm: algorithm,
            publicKey: publicKey,
            firstSeen: now
        )
        return entries.set(host, for: endpoint.key)
    }

    /// A store that cannot be read may still hold the key, so forgetting then fails.
    @discardableResult
    public func forget(_ endpoint: SSHEndpoint) -> Bool {
        entries.remove(endpoint.key)
    }

    @discardableResult
    public func removeAll() -> Bool {
        entries.removeAll()
    }
}
