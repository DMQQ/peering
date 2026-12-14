import Foundation
import Testing

@testable import PeeringKit

@Suite("Which phones the Mac may push to")
struct PushTokenBookTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3600

    private func book(seenHoursAgo: Double?) -> PushTokenBook {
        var book = PushTokenBook(tokensData: nil, lastSeenData: nil, now: now)
        book.set("aa", for: "phone", now: now.addingTimeInterval(-(seenHoursAgo ?? 0) * hour))
        return book
    }

    @Test func aConnectedPhoneIsReachableHoweverLongAgoItWasStamped() {
        #expect(book(seenHoursAgo: 100).pushableToken(for: "phone", presence: .foreground, now: now) == "aa")
        #expect(book(seenHoursAgo: 100).pushableToken(for: "phone", presence: .background, now: now) == "aa")
    }

    @Test func aPhoneSeenAnHourAgoIsReachable() {
        #expect(book(seenHoursAgo: 1).pushableToken(for: "phone", presence: .gone, now: now) == "aa")
    }

    @Test func aPhoneSeenTwentyFiveHoursAgoIsNotReachable() {
        #expect(book(seenHoursAgo: 25).pushableToken(for: "phone", presence: .gone, now: now) == nil)
    }

    @Test func aStampedPhoneIsReachableAgainOnceItIsSeen() {
        var stale = book(seenHoursAgo: 30)
        stale.seen(clientID: "phone", now: now)
        #expect(stale.pushableToken(for: "phone", presence: .gone, now: now) == "aa")
    }

    @Test func aLegacyTokenWithNoStampStartsItsDayAtTheFirstLoad() throws {
        let legacy = try JSONEncoder().encode(["old": "bb"])
        let loaded = PushTokenBook(tokensData: legacy, lastSeenData: nil, now: now)
        #expect(loaded.pushableToken(for: "old", presence: .gone, now: now.addingTimeInterval(23 * hour)) == "bb")
        #expect(loaded.pushableToken(for: "old", presence: .gone, now: now.addingTimeInterval(25 * hour)) == nil)
    }

    @Test func stampsAndTokensSurviveASaveAndLoad() {
        let saved = book(seenHoursAgo: 5)
        let loaded = PushTokenBook(tokensData: saved.encodedTokens(), lastSeenData: saved.encodedLastSeen(), now: now)
        #expect(loaded == saved)
    }

    @Test func theStoredTokensStayReadableByABuildThatKnowsNoStamps() throws {
        let decoded = try JSONDecoder().decode([String: String].self, from: #require(book(seenHoursAgo: 1).encodedTokens()))
        #expect(decoded == ["phone": "aa"])
    }

    @Test func forgettingAPhoneDropsItsToken() {
        var forgetting = book(seenHoursAgo: 0)
        forgetting.set(nil, for: "phone", now: now)
        #expect(forgetting.token(for: "phone") == nil)
        #expect(forgetting.allTokens.isEmpty)
    }

    @Test func theListOfReachableTokensAppliesTheSameRule() {
        var mixed = book(seenHoursAgo: 25)
        mixed.set("cc", for: "fresh", now: now)
        let reachable = mixed.pushableTokens(presence: { _ in .gone }, now: now)
        #expect(reachable == ["fresh": "cc"])
        #expect(mixed.pushableTokens(presence: { $0 == "phone" ? .background : .gone }, now: now).count == 2)
    }

    @Test func aPastTheLimitTokenIsKeptNotDeleted() {
        #expect(book(seenHoursAgo: 25).token(for: "phone") == "aa")
    }
}
