import Testing

@testable import PeeringKit

struct TouchIDDialogSightTests {
    private let start = ContinuousClock.now
    private let dialog = TouchIDDialog(processID: 900, windowID: 41)

    private func after(_ milliseconds: Int) -> ContinuousClock.Instant {
        start + .milliseconds(milliseconds)
    }

    @Test func nothingIsKnownBeforeTheFirstLook() {
        let sight = TouchIDDialogSight()
        #expect(sight.answer(at: start) == .stale)
    }

    @Test func aRecentLookThatFoundNoDialogAnswersWithoutAnother() {
        var sight = TouchIDDialogSight()
        sight.saw(nil, at: start)
        #expect(sight.answer(at: after(100)) == .nothingToAdvance)
    }

    @Test func aDialogSeenRecentlyIsOneToAdvance() {
        var sight = TouchIDDialogSight()
        sight.saw(dialog, at: start)
        #expect(sight.answer(at: after(100)) == .unadvanced(dialog))
    }

    /// An answer older than two looks of the watch is one the watch is no longer keeping.
    @Test func anAnswerGoesStaleOnceItIsOlderThanItsLifetime() {
        var sight = TouchIDDialogSight()
        sight.saw(nil, at: start)
        let lifetime = TouchIDDialogSight.lifetime
        #expect(sight.answer(at: start + lifetime) == .nothingToAdvance)
        #expect(sight.answer(at: start + lifetime + .milliseconds(1)) == .stale)
    }

    @Test func aDialogSeenTooLongAgoIsNotActedOn() {
        var sight = TouchIDDialogSight()
        sight.saw(dialog, at: start)
        #expect(sight.answer(at: start + TouchIDDialogSight.lifetime + .milliseconds(1)) == .stale)
    }

    @Test func aNewLookMakesAStaleAnswerGoodAgain() {
        var sight = TouchIDDialogSight()
        sight.saw(nil, at: start)
        sight.saw(dialog, at: after(5000))
        #expect(sight.answer(at: after(5001)) == .unadvanced(dialog))
    }

    /// One press per dialog: a dialog that stays after its button was pressed is not pressed again for every key.
    @Test func aDialogBeingAdvancedIsNotOfferedAgainWhileItStays() {
        var sight = TouchIDDialogSight()
        sight.saw(dialog, at: start)
        sight.advancing(dialog)
        #expect(sight.answer(at: after(10)) == .nothingToAdvance)
        sight.saw(dialog, at: after(250))
        #expect(sight.answer(at: after(260)) == .nothingToAdvance)
    }

    @Test func aLaterDialogIsAdvancedInItsTurn() {
        var sight = TouchIDDialogSight()
        sight.saw(dialog, at: start)
        sight.advancing(dialog)
        let next = TouchIDDialog(processID: 900, windowID: 42)
        sight.saw(next, at: after(250))
        #expect(sight.answer(at: after(260)) == .unadvanced(next))
    }

    /// The watch looks on its own queue and reports on the input queue, where a look made from there can land first.
    @Test func aLookOlderThanTheOneHeldDoesNotReplaceIt() {
        var sight = TouchIDDialogSight()
        sight.saw(dialog, at: after(300))
        sight.saw(nil, at: after(200))
        #expect(sight.answer(at: after(310)) == .unadvanced(dialog))
    }

    // MARK: - While the watch looks

    @Test func nobodyTypingIsNoReasonToLook() {
        var sight = TouchIDDialogSight()
        #expect(sight.isWorthWatching(at: start) == false)
        sight.saw(dialog, at: start)
        #expect(sight.isWorthWatching(at: start) == false)
    }

    @Test func theWatchOutlivesTheLastKeyAndThenEnds() {
        var sight = TouchIDDialogSight()
        let watched = TouchIDDialogSight.watchAfterTyping
        sight.typed(at: start)
        sight.typed(at: after(1000))
        #expect(sight.isWorthWatching(at: after(1000) + watched))
        #expect(sight.isWorthWatching(at: after(1001) + watched) == false)
    }
}
