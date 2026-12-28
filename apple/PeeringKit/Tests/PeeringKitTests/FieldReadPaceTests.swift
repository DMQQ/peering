import RemoteCore
import Testing

@testable import PeeringKit

@Suite("When the field a phone types into is read")
struct FieldReadPaceTests {
    private let start = ContinuousClock.now

    private func at(_ milliseconds: Int) -> ContinuousClock.Instant {
        start + .milliseconds(milliseconds)
    }

    /// A field whose app announced three changes in a row, the last read at 300 ms.
    private func provenField(process: Int32 = 1) -> FieldReadPace {
        var pace = FieldReadPace()
        pace.watch(process: process, isObserved: true, at: at(0))
        pace.didRead(startedAt: at(0), found: .none)
        for time in [100, 200, 300] {
            pace.announced(.contents, at: at(time - 10))
            pace.didRead(startedAt: at(time), found: .contents)
        }
        return pace
    }

    @Test func aFieldNobodyAnnouncesForIsReadOnEveryBeat() {
        var pace = FieldReadPace()
        pace.watch(process: 1, isObserved: false, at: at(0))
        pace.didRead(startedAt: at(0), found: .none)
        #expect(pace.shouldRead(at: at(100)))
        pace.didRead(startedAt: at(60_000), found: .none)
        #expect(pace.shouldRead(at: at(60_100)))
    }

    @Test func anObserverThatHasProvedNothingIsNotReliedOn() {
        var pace = FieldReadPace()
        pace.watch(process: 1, isObserved: true, at: at(0))
        pace.didRead(startedAt: at(60_000), found: .none)
        #expect(pace.shouldRead(at: at(60_100)))
    }

    @Test func aProvenFieldIsReadTwiceASecondOnceItIsQuiet() {
        var pace = provenField()
        pace.didRead(startedAt: at(2_400), found: .none)
        #expect(!pace.shouldRead(at: at(2_500)))
        #expect(!pace.shouldRead(at: at(2_800)))
        #expect(pace.shouldRead(at: at(2_900)))
    }

    @Test func aProvenFieldIsStillReadOnEveryBeatForTwoSecondsAfterAChange() {
        var pace = provenField()
        pace.didRead(startedAt: at(2_100), found: .none)
        #expect(pace.shouldRead(at: at(2_200)))
    }

    @Test func inputOnTheMacBringsBackTheFullPace() {
        var pace = provenField()
        pace.didRead(startedAt: at(9_950), found: .none)
        pace.stirred(at: at(10_000))
        #expect(pace.shouldRead(at: at(10_050)))
        pace.didRead(startedAt: at(11_850), found: .none)
        #expect(pace.shouldRead(at: at(11_950)))
        pace.didRead(startedAt: at(12_100), found: .none)
        #expect(!pace.shouldRead(at: at(12_200)))
    }

    @Test func anAnnouncementIsReadAtOnceInAQuietField() {
        var pace = provenField()
        pace.didRead(startedAt: at(9_900), found: .none)
        #expect(!pace.shouldRead(at: at(10_000)))
        pace.announced(.contents, at: at(10_010))
        #expect(pace.shouldRead(at: at(10_030)))
    }

    @Test func aChangeTheAppNeverAnnouncesPutsItBackOnEveryBeatForGood() {
        var pace = provenField()
        pace.didRead(startedAt: at(10_000), found: .contents)
        pace.didRead(startedAt: at(20_000), found: .none)
        #expect(pace.shouldRead(at: at(20_100)))

        // Another field of the same app proves nothing any more.
        pace.watch(process: 1, isObserved: true, at: at(30_000))
        for time in [30_100, 30_200, 30_300] {
            pace.announced(.contents, at: at(time - 10))
            pace.didRead(startedAt: at(time), found: .contents)
        }
        pace.didRead(startedAt: at(40_000), found: .none)
        #expect(pace.shouldRead(at: at(40_100)))
    }

    @Test func anAnnouncementThatComesJustAfterItsChangeWasReadStillCounts() {
        var pace = provenField()
        pace.didRead(startedAt: at(10_000), found: .contents)
        pace.announced(.contents, at: at(10_200))
        pace.didRead(startedAt: at(20_000), found: .none)
        #expect(!pace.shouldRead(at: at(20_100)))
    }

    @Test func anAnnouncementLongAfterTheChangeDoesNotCount() {
        var pace = provenField()
        pace.didRead(startedAt: at(10_000), found: .contents)
        pace.announced(.contents, at: at(10_400))
        pace.didRead(startedAt: at(20_000), found: .none)
        #expect(pace.shouldRead(at: at(20_100)))
    }

    @Test func anotherAppStillEarnsItsTrustAfterOneWasCaughtSilent() {
        var pace = provenField(process: 1)
        pace.didRead(startedAt: at(10_000), found: .contents)
        pace.watch(process: 2, isObserved: true, at: at(11_000))
        for time in [11_100, 11_200, 11_300] {
            pace.announced(.contents, at: at(time - 10))
            pace.didRead(startedAt: at(time), found: .contents)
        }
        pace.didRead(startedAt: at(20_000), found: .none)
        #expect(!pace.shouldRead(at: at(20_100)))
    }

    @Test func aNewFieldHasToProveItselfAgain() {
        var pace = provenField()
        pace.watch(process: 1, isObserved: true, at: at(1_000))
        pace.didRead(startedAt: at(20_000), found: .none)
        #expect(pace.shouldRead(at: at(20_100)))
    }

    @Test func aCaretMovedByScrollingIsNotHeldAgainstTheApp() {
        var pace = provenField()
        pace.stirred(at: at(9_500))
        pace.didRead(startedAt: at(10_000), found: .caret)
        pace.didRead(startedAt: at(20_000), found: .none)
        #expect(!pace.shouldRead(at: at(20_100)))
    }

    @Test func aCaretThatMovesByItselfUnannouncedIs() {
        var pace = provenField()
        pace.didRead(startedAt: at(10_000), found: .caret)
        pace.didRead(startedAt: at(20_000), found: .none)
        #expect(pace.shouldRead(at: at(20_100)))
    }

    @Test func aMovedWindowExplainsAMovedCaretButNotNewText() {
        var moved = provenField()
        moved.announced(.layout, at: at(9_990))
        moved.didRead(startedAt: at(10_000), found: .caret)
        moved.didRead(startedAt: at(20_000), found: .none)
        #expect(!moved.shouldRead(at: at(20_100)))

        var typed = provenField()
        typed.announced(.layout, at: at(9_990))
        typed.didRead(startedAt: at(10_000), found: .contents)
        typed.didRead(startedAt: at(20_000), found: .none)
        #expect(typed.shouldRead(at: at(20_100)))
    }

    @Test func anAnnouncementWaitsForItsPairButNeverPastTheNextBeat() {
        let pace = provenField()
        #expect(pace.delay(afterAnnouncementAt: at(5_000)) == .milliseconds(20))
        #expect(pace.delay(afterAnnouncementAt: at(330)) == .milliseconds(70))
    }

    @Test func aChangeOfTextOrSelectionIsOneOfContents() {
        let field = FieldState(text: "a", selectionLocation: 1, selectionLength: 0, caret: nil)
        var longer = field
        longer.text = "ab"
        var selected = field
        selected.selectionLength = 1
        var moved = field
        moved.caret = NormalizedPoint(x: 0.5, y: 0.5)
        #expect(FieldReadPace.change(from: field, to: longer) == .contents)
        #expect(FieldReadPace.change(from: field, to: selected) == .contents)
        #expect(FieldReadPace.change(from: field, to: moved) == .caret)
        #expect(FieldReadPace.change(from: field, to: field) == .none)
        #expect(FieldReadPace.change(from: nil, to: field) == .none)
    }
}
