import PeeringKit
import Testing

struct NotificationAskTests {
    private func owed() -> NotificationAsk {
        var ask = NotificationAsk()
        ask.somethingToTell()
        return ask
    }

    @Test func nothingIsAskedBeforeThereIsSomethingToTell() {
        var ask = NotificationAsk()
        let asked = ask.take(isAppInFront: true, isCoverUp: false)
        #expect(!asked)
        #expect(!ask.isOwed)
    }

    @Test func theQuestionIsPutOnceThereIsSomethingToTell() {
        var ask = owed()
        let asked = ask.take(isAppInFront: true, isCoverUp: false)
        #expect(asked)
    }

    @Test func theQuestionIsPutOnlyOnce() {
        var ask = owed()
        _ = ask.take(isAppInFront: true, isCoverUp: false)
        ask.somethingToTell()
        let askedAgain = ask.take(isAppInFront: true, isCoverUp: false)
        #expect(!askedAgain)
        #expect(!ask.isOwed)
    }

    @Test func aConnectingOrReconnectingCoverHoldsTheQuestionUntilItIsGone() {
        var ask = owed()
        let askedUnderCover = ask.take(isAppInFront: true, isCoverUp: true)
        #expect(!askedUnderCover)
        #expect(ask.isOwed)
        let askedOnceGone = ask.take(isAppInFront: true, isCoverUp: false)
        #expect(askedOnceGone)
    }

    @Test func anAppThatIsNotInFrontIsAskedWhenItReturns() {
        var ask = owed()
        let askedWhileAway = ask.take(isAppInFront: false, isCoverUp: false)
        #expect(!askedWhileAway)
        #expect(ask.isOwed)
        let askedOnReturn = ask.take(isAppInFront: true, isCoverUp: false)
        #expect(askedOnReturn)
    }
}
