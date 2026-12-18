import Foundation
import PeeringKit

/// The APNs tokens phones have registered with this Mac, kept across a restart of it. The rules live in ``PushTokenBook``; this holds one and saves it.
final class PushTokenStore: @unchecked Sendable {
    static let shared = PushTokenStore()

    private static let tokensKey = "Peering.pushTokens"
    private static let lastSeenKey = "Peering.pushTokenLastSeen"

    private let lock = NSLock()
    private var book: PushTokenBook

    init() {
        let defaults = UserDefaults.standard
        book = PushTokenBook(
            tokensData: defaults.data(forKey: Self.tokensKey),
            lastSeenData: defaults.data(forKey: Self.lastSeenKey),
            now: Date()
        )
        // Saved at once so the day an unstamped token is given at first load does not restart at every launch.
        Self.save(book)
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

    func pushableTokens(presence: (String) -> PhonePresence) -> [String: String] {
        lock.withLock { book.pushableTokens(presence: presence, now: Date()) }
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

    private func update(_ change: (inout PushTokenBook) -> Void) {
        let updated = lock.withLock { () -> PushTokenBook in
            change(&book)
            return book
        }
        Self.save(updated)
    }

    private static func save(_ book: PushTokenBook) {
        let defaults = UserDefaults.standard
        if let tokens = book.encodedTokens() { defaults.set(tokens, forKey: tokensKey) }
        if let lastSeen = book.encodedLastSeen() { defaults.set(lastSeen, forKey: lastSeenKey) }
    }
}
