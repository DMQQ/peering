import Foundation

/// Where the Mac keeps its ``PushTokenBook`` between launches: the tokens under one key and the stamps under another.
public struct PushTokenBookStorage {
    public static let tokensKey = "Peering.pushTokens"
    public static let lastSeenKey = "Peering.pushTokenLastSeen"

    public struct Loaded {
        public let book: PushTokenBook
        /// The stored values this build could not read. Each is left as it is until the next save, which keeps it aside first.
        public let unreadable: [UnreadableStoredValue]
    }

    private let tokens: DefaultsSlot<[String: String]>
    private let lastSeen: DefaultsSlot<[String: TimeInterval]>

    public init(defaults: UserDefaults = .standard) {
        tokens = DefaultsSlot(key: Self.tokensKey, defaults: defaults)
        lastSeen = DefaultsSlot(key: Self.lastSeenKey, defaults: defaults)
    }

    /// Tokens this build cannot read give an empty book. The one thing written is the stamps, when a token had none and they could be read: the day it is given here must not restart at every launch.
    public func load(now: Date) -> Loaded {
        let storedTokens = tokens.load()
        let storedLastSeen = lastSeen.load()
        let seconds = storedLastSeen.value ?? [:]
        let book = PushTokenBook(tokens: storedTokens.value ?? [:], lastSeenSeconds: seconds, now: now)

        var unreadable: [UnreadableStoredValue] = []
        if case .unreadable(let value) = storedTokens { unreadable.append(value) }
        if case .unreadable(let value) = storedLastSeen {
            unreadable.append(value)
        } else if book.allTokens.keys.contains(where: { seconds[$0] == nil }) {
            lastSeen.saveOrLog(book.lastSeenSeconds)
        }
        return Loaded(book: book, unreadable: unreadable)
    }

    public func save(_ book: PushTokenBook) {
        tokens.saveOrLog(book.allTokens)
        lastSeen.saveOrLog(book.lastSeenSeconds)
    }
}
