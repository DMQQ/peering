import Foundation
import os

private let dictionaryLog = Logger(subsystem: "pl.dmq.peering", category: "ssh")

/// One Keychain entry holding a JSON dictionary, the shape the three SSH stores share.
///
/// An entry that cannot be read (the Keychain did not answer, or the bytes do not decode) is not an empty one. Every change reads first and refuses, so a save never replaces what it could not see.
struct SSHSecretDictionary<Value: Codable & Sendable>: Sendable {
    let backend: any SSHSecretBackend
    let service: String
    let account: String

    /// `nil` when the entry cannot be read, which is not the same as holding nothing.
    func load() -> [String: Value]? {
        switch backend.read(service: service, account: account) {
        case .absent:
            return [:]
        case .unreadable:
            return nil
        case .value(let data):
            do {
                return try JSONDecoder().decode([String: Value].self, from: data)
            } catch {
                dictionaryLog.error("\(service, privacy: .public) does not decode: \(String(describing: error), privacy: .public)")
                return nil
            }
        }
    }

    /// - Returns: `false` when the entry could not be read or written, and nothing was stored.
    func set(_ value: Value, for key: String) -> Bool {
        guard var entries = load() else { return refused() }
        entries[key] = value
        return write(entries)
    }

    /// - Returns: `true` when the key is gone afterwards, including when it was never there. An entry that cannot be read may still hold it, so that is `false`.
    func remove(_ key: String) -> Bool {
        guard var entries = load() else { return refused() }
        guard entries.removeValue(forKey: key) != nil else { return true }
        return write(entries)
    }

    /// Deletes the entry without reading it: forgetting everything spares nothing an unreadable entry could hold.
    func removeAll() -> Bool {
        backend.remove(service: service, account: account)
    }

    private func refused() -> Bool {
        dictionaryLog.error("\(service, privacy: .public) cannot be read; refusing to change it")
        return false
    }

    private func write(_ entries: [String: Value]) -> Bool {
        do {
            return backend.write(try JSONEncoder().encode(entries), service: service, account: account)
        } catch {
            dictionaryLog.error("could not encode \(service, privacy: .public): \(String(describing: error), privacy: .public)")
            return false
        }
    }
}
