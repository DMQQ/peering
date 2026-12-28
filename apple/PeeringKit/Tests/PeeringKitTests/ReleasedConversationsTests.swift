import Foundation
import Testing

@testable import PeeringKit

@Suite("When a chat was closed is remembered only while it can still change whether its file looks open elsewhere")
struct ReleasedConversationsTests {
    private let closed = Date(timeIntervalSince1970: 1_000_000)

    @Test func aConversationJustClosedIsRemembered() {
        var released = ReleasedConversations()

        released.released("a", at: closed)

        #expect(released.times == ["a": closed])
    }

    @Test func closingTheSameConversationAgainKeepsTheLaterTime() {
        var released = ReleasedConversations()
        released.released("a", at: closed)

        released.released("a", at: closed.addingTimeInterval(30))

        #expect(released.times == ["a": closed.addingTimeInterval(30)])
    }

    @Test func oneClosedLongAgoIsForgottenWhenTheNextIsClosed() {
        var released = ReleasedConversations()
        released.released("old", at: closed)
        let later = closed.addingTimeInterval(ReleasedConversations.horizon)

        released.released("new", at: later)

        #expect(released.times == ["new": later])
    }

    @Test func aTimeThatCanStillClaimAWriteAsOursIsKept() {
        var released = ReleasedConversations()
        released.released("a", at: closed)
        // The last write this app's own close can account for, still inside the window in which a file reads as open.
        let ourLastWrite = closed.addingTimeInterval(ConversationOpenElsewhere.flushSlack)
        let now = closed.addingTimeInterval(ReleasedConversations.horizon - 1)

        released.released("b", at: now)

        #expect(released.times["a"] == closed)
        #expect(!ConversationOpenElsewhere.isLikely(modified: ourLastWrite, now: now, releasedAt: released.times["a"]))
        #expect(ConversationOpenElsewhere.isLikely(modified: ourLastWrite, now: now, releasedAt: nil))
    }

    @Test(arguments: [-60.0, 0, 5, 5.5, 60, 124.5])
    func aForgottenTimeCouldNoLongerHaveChangedTheAnswer(secondsAfterClose: Double) {
        let modified = closed.addingTimeInterval(secondsAfterClose)
        let now = closed.addingTimeInterval(ReleasedConversations.horizon)

        #expect(
            ConversationOpenElsewhere.isLikely(modified: modified, now: now, releasedAt: closed)
                == ConversationOpenElsewhere.isLikely(modified: modified, now: now, releasedAt: nil)
        )
    }
}
