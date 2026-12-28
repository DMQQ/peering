import Foundation
import Security
import os

private let secretLog = Logger(subsystem: "pl.dmq.peering", category: "ssh")

/// What a read of one secret found. `absent` is the ordinary first run; `unreadable` means the entry may well exist but cannot be reached now, and its contents must not be overwritten.
public enum SSHSecretRead: Sendable, Equatable {
    case value(Data)
    case absent
    case unreadable(OSStatus)
}

/// A protocol so stores can be tested: a test binary that calls `SecItemAdd` can hang on a prompt or return `errSecMissingEntitlement`, depending on how it was signed.
public protocol SSHSecretBackend: Sendable {
    func read(service: String, account: String) -> SSHSecretRead
    /// Returns whether it was actually written. Callers must not report success on `false`.
    @discardableResult
    func write(_ data: Data, service: String, account: String) -> Bool
    @discardableResult
    func remove(service: String, account: String) -> Bool
}

/// The Keychain, with three rules: `AfterFirstUnlockThisDeviceOnly` (readable at launch after reboot, never restorable onto another device); writes report failure (a silent `true` tells the user a password was saved when it was not); and unreadable is not empty (any status other than `errSecItemNotFound` reads as ``SSHSecretRead/unreadable(_:)``, because overwriting what is there is the opposite of asking for a password).
public struct KeychainSecretBackend: SSHSecretBackend {
    public init() {}

    /// The item every shipped build wrote. Changing a field strands what that build saved.
    static func item(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    /// Stated on an update as well as an insert, so an entry written by an older build gets its accessibility rewritten.
    static func attributes(_ data: Data) -> [String: Any] {
        [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
    }

    public func read(service: String, account: String) -> SSHSecretRead {
        var query = Self.item(service: service, account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data else { return .unreadable(errSecDecode) }
            return .value(data)
        case errSecItemNotFound:
            return .absent
        default:
            secretLog.error("keychain read failed (\(status, privacy: .public)) for \(service, privacy: .public)")
            return .unreadable(status)
        }
    }

    @discardableResult
    public func write(_ data: Data, service: String, account: String) -> Bool {
        let query = Self.item(service: service, account: account)
        let attributes = Self.attributes(data)

        let updated = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updated == errSecSuccess { return true }
        guard updated == errSecItemNotFound else {
            secretLog.error("keychain update failed (\(updated, privacy: .public)) for \(service, privacy: .public)")
            return false
        }

        let insert = query.merging(attributes) { _, new in new }
        let added = SecItemAdd(insert as CFDictionary, nil)
        guard added == errSecSuccess else {
            secretLog.error("keychain add failed (\(added, privacy: .public)) for \(service, privacy: .public)")
            return false
        }
        return true
    }

    @discardableResult
    public func remove(service: String, account: String) -> Bool {
        let status = SecItemDelete(Self.item(service: service, account: account) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

/// Secrets in a dictionary for tests and previews. A class because stores expect the same contents back; the lock makes it `Sendable`.
public final class InMemorySecretBackend: SSHSecretBackend, @unchecked Sendable {
    /// Guards every property below.
    private let lock = NSLock()
    private var storage: [String: Data] = [:]
    private var readFailure: OSStatus?

    public init() {}

    private func key(_ service: String, _ account: String) -> String { "\(service)/\(account)" }

    public func read(service: String, account: String) -> SSHSecretRead {
        lock.withLock {
            if let readFailure { return .unreadable(readFailure) }
            return storage[key(service, account)].map(SSHSecretRead.value) ?? .absent
        }
    }

    @discardableResult
    public func write(_ data: Data, service: String, account: String) -> Bool {
        lock.withLock { storage[key(service, account)] = data }
        return true
    }

    @discardableResult
    public func remove(service: String, account: String) -> Bool {
        lock.withLock { storage.removeValue(forKey: key(service, account)) != nil }
    }

    public var isEmpty: Bool {
        lock.withLock { storage.isEmpty }
    }

    /// Reads answer `unreadable` while writes still land, so a test sees the store refuse the write and not the backend.
    public func refuseReads(with status: OSStatus = errSecInteractionNotAllowed) {
        lock.withLock { readFailure = status }
    }

    public func allowReads() {
        lock.withLock { readFailure = nil }
    }

    /// The bytes in an entry whatever ``refuseReads(with:)`` says: what a test looks at to see that nothing was overwritten.
    public func stored(service: String, account: String) -> Data? {
        lock.withLock { storage[key(service, account)] }
    }
}
