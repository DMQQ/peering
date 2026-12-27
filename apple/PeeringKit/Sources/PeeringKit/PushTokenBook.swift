import Foundation

/// The APNs tokens phones have registered with a Mac, and when each phone was last seen.
///
/// The two are stored apart (tokens as `[clientID: hex]`, stamps as `[clientID: seconds]`) so a build from before the stamps still reads the tokens.
public struct PushTokenBook: Sendable, Equatable {
    /// A phone silent for longer than this is not pushed to: an uninstalled or abandoned app would otherwise be notified for ever.
    public static let silenceLimit: TimeInterval = 24 * 60 * 60

    private var tokens: [String: String]
    private var lastSeen: [String: Date]

    /// A token with no stamp counts as seen `now`, so tokens saved by a build without stamps start their 24 hours at the first load.
    public init(tokens: [String: String], lastSeenSeconds: [String: TimeInterval], now: Date) {
        self.tokens = tokens
        lastSeen = Dictionary(uniqueKeysWithValues: tokens.keys.map { id in
            (id, lastSeenSeconds[id].map { Date(timeIntervalSince1970: $0) } ?? now)
        })
    }

    /// Takes bytes it cannot decode for nothing stored. The Mac's own store reads through ``PushTokenBookStorage``, which reports them.
    public init(tokensData: Data?, lastSeenData: Data?, now: Date) {
        self.init(
            tokens: tokensData.flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:],
            lastSeenSeconds: lastSeenData.flatMap { try? JSONDecoder().decode([String: TimeInterval].self, from: $0) } ?? [:],
            now: now
        )
    }

    public var allTokens: [String: String] { tokens }

    /// The stamps as they are stored: seconds since 1970 by phone.
    public var lastSeenSeconds: [String: TimeInterval] { lastSeen.mapValues(\.timeIntervalSince1970) }

    public func token(for clientID: String) -> String? { tokens[clientID] }

    /// Storing a token stamps the phone; `nil` forgets both.
    public mutating func set(_ token: String?, for clientID: String, now: Date) {
        tokens[clientID] = token
        lastSeen[clientID] = token == nil ? nil : now
    }

    public mutating func forgetAll() {
        tokens = [:]
        lastSeen = [:]
    }

    /// Ignored for a phone with no token: there is nothing to keep alive.
    public mutating func seen(clientID: String, now: Date) {
        guard tokens[clientID] != nil else { return }
        lastSeen[clientID] = now
    }

    /// The token, only if the phone may be pushed to. See ``PushPolicy/mayReach(presence:lastSeen:now:)``.
    public func pushableToken(for clientID: String, presence: PhonePresence, now: Date) -> String? {
        guard let token = tokens[clientID],
              PushPolicy.mayReach(presence: presence, lastSeen: lastSeen[clientID], now: now) else { return nil }
        return token
    }

    public func pushableTokens(presence: (String) -> PhonePresence, now: Date) -> [String: String] {
        tokens.filter { clientID, _ in
            PushPolicy.mayReach(presence: presence(clientID), lastSeen: lastSeen[clientID], now: now)
        }
    }

    public func encodedTokens() -> Data? { try? JSONEncoder().encode(tokens) }

    public func encodedLastSeen() -> Data? { try? JSONEncoder().encode(lastSeenSeconds) }
}
