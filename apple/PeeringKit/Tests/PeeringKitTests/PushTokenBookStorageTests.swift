import Foundation
import Testing

@testable import PeeringKit

@Suite("The Mac's stored push tokens survive a launch and a build that cannot read them")
struct PushTokenBookStorageTests {
    private let temporary = TemporaryDefaults()
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3600
    private let tokensKey = PushTokenBookStorage.tokensKey
    private let lastSeenKey = PushTokenBookStorage.lastSeenKey

    private func defaults(tokens: String?, lastSeen: String?) -> UserDefaults {
        let defaults = temporary.make()
        if let tokens { defaults.set(Data(tokens.utf8), forKey: tokensKey) }
        if let lastSeen { defaults.set(Data(lastSeen.utf8), forKey: lastSeenKey) }
        return defaults
    }

    private func hasNothingAside(_ defaults: UserDefaults) -> Bool {
        defaults.object(forKey: tokensKey + ".unreadable") == nil && defaults.object(forKey: lastSeenKey + ".unreadable") == nil
    }

    @Test func aSavedBookComesBackAsItWasAndIsStoredAsTheOlderBuildsWroteIt() throws {
        let defaults = temporary.make()
        let storage = PushTokenBookStorage(defaults: defaults)
        var book = storage.load(now: now).book
        book.set("aa", for: "phone", now: now - 5 * hour)
        book.set("bb", for: "tablet", now: now)

        storage.save(book)

        let loaded = storage.load(now: now + 2 * hour)
        #expect(loaded.book == book)
        #expect(loaded.unreadable.isEmpty)
        let tokens = try JSONDecoder().decode([String: String].self, from: #require(defaults.data(forKey: tokensKey)))
        let stamps = try JSONDecoder().decode([String: TimeInterval].self, from: #require(defaults.data(forKey: lastSeenKey)))
        #expect(tokens == ["phone": "aa", "tablet": "bb"])
        #expect(stamps == ["phone": 2_000_000_000 - 5 * 3600, "tablet": 2_000_000_000])
    }

    /// The store used to save the whole book back the moment it was loaded.
    @Test func aLaunchWritesNothingOverTokensAndStampsItCouldRead() {
        let tokens = #"{ "phone" : "aa" }"#
        let lastSeen = #"{ "phone" : 1999990000, "gone" : 1999000000 }"#
        let defaults = defaults(tokens: tokens, lastSeen: lastSeen)

        let loaded = PushTokenBookStorage(defaults: defaults).load(now: now)

        #expect(loaded.book.allTokens == ["phone": "aa"])
        #expect(loaded.unreadable.isEmpty)
        #expect(defaults.data(forKey: tokensKey) == Data(tokens.utf8))
        #expect(defaults.data(forKey: lastSeenKey) == Data(lastSeen.utf8))
    }

    @Test func tokensThisBuildCannotReadAreReportedLeftAloneAndKeptAsideOnTheNextSave() {
        let tokens = #"{"version":2,"tokens":[{"phone":"aa"}]}"#
        let lastSeen = #"{"phone":1999990000}"#
        let defaults = defaults(tokens: tokens, lastSeen: lastSeen)
        let storage = PushTokenBookStorage(defaults: defaults)

        let loaded = storage.load(now: now)

        #expect(loaded.book.allTokens.isEmpty)
        #expect(loaded.unreadable == [UnreadableStoredValue(key: tokensKey, byteCount: tokens.utf8.count, reason: .typeMismatch)])
        #expect(defaults.data(forKey: tokensKey) == Data(tokens.utf8))
        #expect(defaults.data(forKey: lastSeenKey) == Data(lastSeen.utf8))
        #expect(hasNothingAside(defaults))

        var book = loaded.book
        book.set("cc", for: "tablet", now: now)
        storage.save(book)

        #expect(defaults.data(forKey: tokensKey + ".unreadable") == Data(tokens.utf8))
        #expect(storage.load(now: now).book == book)
    }

    @Test func aTokenWithNoStampIsGivenItsDayOnceNotAtEveryLaunch() {
        let tokens = #"{"old":"bb"}"#
        let defaults = defaults(tokens: tokens, lastSeen: nil)
        let storage = PushTokenBookStorage(defaults: defaults)

        let first = storage.load(now: now)
        let second = storage.load(now: now + 20 * hour)

        #expect(second.book == first.book)
        #expect(second.book.pushableToken(for: "old", presence: .gone, now: now + 23 * hour) == "bb")
        #expect(second.book.pushableToken(for: "old", presence: .gone, now: now + 25 * hour) == nil)
        #expect(defaults.data(forKey: tokensKey) == Data(tokens.utf8))
    }

    @Test func aStampGivenAtLaunchLeavesTheOtherPhonesStampsAsTheyWere() throws {
        let defaults = defaults(tokens: #"{"old":"bb","phone":"aa"}"#, lastSeen: #"{"phone":1999990000}"#)

        _ = PushTokenBookStorage(defaults: defaults).load(now: now)

        let stamps = try JSONDecoder().decode([String: TimeInterval].self, from: #require(defaults.data(forKey: lastSeenKey)))
        #expect(stamps == ["old": 2_000_000_000, "phone": 1_999_990_000])
    }

    @Test func stampsThisBuildCannotReadAreReportedLeftByALaunchAndKeptAsideOnTheNextSave() {
        let lastSeen = #"[{"phone":"yesterday"}]"#
        let defaults = defaults(tokens: #"{"phone":"aa"}"#, lastSeen: lastSeen)
        let storage = PushTokenBookStorage(defaults: defaults)

        let loaded = storage.load(now: now)

        #expect(loaded.book.pushableToken(for: "phone", presence: .gone, now: now + hour) == "aa")
        #expect(loaded.unreadable == [UnreadableStoredValue(key: lastSeenKey, byteCount: lastSeen.utf8.count, reason: .typeMismatch)])
        #expect(defaults.data(forKey: lastSeenKey) == Data(lastSeen.utf8))
        #expect(hasNothingAside(defaults))

        var book = loaded.book
        book.seen(clientID: "phone", now: now + hour)
        storage.save(book)

        #expect(defaults.data(forKey: lastSeenKey + ".unreadable") == Data(lastSeen.utf8))
        #expect(defaults.object(forKey: tokensKey + ".unreadable") == nil)
        #expect(storage.load(now: now + 2 * hour).book == book)
    }
}
