import Foundation
import PeeringKit
import os

/// The APNs tokens phones have registered with this Mac, kept across a restart of it. The rules live in ``PushTokenBook`` and what is read and written in ``PushTokenBookStorage``; this holds the book and saves it.
final class PushTokenStore: @unchecked Sendable {
    static let shared = PushTokenStore()

    private let storage = HostDefaults.standard.pushTokens
    private let lock = NSLock()
    /// Guarded by `lock`.
    private var book: PushTokenBook

    init() {
        let loaded = storage.load(now: Date())
        book = loaded.book
        for unreadable in loaded.unreadable {
            terminalLog.error(
                "\(unreadable.key, privacy: .public) could not be read (\(unreadable.byteCount) bytes, \(unreadable.reason.rawValue, privacy: .public)); it is left as it is, and kept aside when the tokens are next saved"
            )
        }
    }

    /// One phone's token whatever its age, or `nil` for a phone that has never registered or has asked to be forgotten. For unpairing, which must find a token that may no longer be pushable.
    func token(for clientID: String) -> String? {
        lock.withLock { book.token(for: clientID) }
    }

    /// The phone a token belongs to, for a push site that holds only the token.
    func clientID(forToken token: String) -> String? {
        lock.withLock { book.allTokens.first { $0.value == token }?.key }
    }

    /// Every stored token, pushable or not.
    func tokensByClient() -> [String: String] {
        lock.withLock { book.allTokens }
    }

    /// The only way a push site gets a token: `nil` for a phone that is neither connected nor seen in the last 24 hours.
    func pushableToken(for clientID: String, presence: PhonePresence) -> String? {
        lock.withLock { book.pushableToken(for: clientID, presence: presence, now: Date()) }
    }

    /// `presence` takes the presence registry's lock, so it is asked of a copy of the book, with this store's lock let go.
    func pushableTokens(presence: (String) -> PhonePresence) -> [String: String] {
        let held = lock.withLock { book }
        return held.pushableTokens(presence: presence, now: Date())
    }

    func set(_ token: String?, for clientID: String) {
        update { $0.set(token, for: clientID, now: Date()) }
    }

    /// A phone's session began or ended.
    func seen(clientID: String) {
        update { $0.seen(clientID: clientID, now: Date()) }
    }

    func forget(clientID: String) {
        set(nil, for: clientID)
    }

    func forgetAll() {
        update { $0.forgetAll() }
    }

    /// Saved only when something changed: a phone with no token ending its session would otherwise write an empty book over tokens this build could not read.
    private func update(_ change: (inout PushTokenBook) -> Void) {
        let changed = lock.withLock { () -> PushTokenBook? in
            let before = book
            change(&book)
            return book == before ? nil : book
        }
        if let changed { storage.save(changed) }
    }
}
