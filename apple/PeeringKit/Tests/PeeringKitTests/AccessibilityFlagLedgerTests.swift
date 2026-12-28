import Testing

@testable import PeeringKit

@Suite("Switches turned on in other apps are turned off again")
struct AccessibilityFlagLedgerTests {
    private typealias Setting = AccessibilityFlagLedger.Setting
    private let start = ContinuousClock.now

    @Test func aBrowserIsAskedWithBothSwitchesAndAnyOtherAppWithOne() {
        var ledger = AccessibilityFlagLedger()
        let browser = ledger.expose(1, isChromiumBrowser: true, at: start) { _ in false }
        #expect(browser == [.manualAccessibility, .enhancedUserInterface])
        let other = ledger.expose(2, isChromiumBrowser: false, at: start) { _ in nil }
        #expect(other == [.manualAccessibility])
    }

    @Test func anAppAlreadyAskedIsNotAskedAgain() {
        var ledger = AccessibilityFlagLedger()
        _ = ledger.expose(1, isChromiumBrowser: true, at: start) { _ in false }
        let again = ledger.expose(1, isChromiumBrowser: true, at: start) { _ in false }
        #expect(again.isEmpty)
    }

    @Test func aSwitchFoundOnIsNeitherSetNorTurnedOff() {
        var ledger = AccessibilityFlagLedger()
        let raised = ledger.expose(1, isChromiumBrowser: true, at: start) { $0 == .enhancedUserInterface }
        #expect(raised == [.manualAccessibility])
        let taken = ledger.takeAll(screenReaderRuns: false)
        #expect(taken == [Setting(process: 1, flag: .manualAccessibility)])
    }

    @Test func aStopTurnsOffEverySwitchOnce() {
        var ledger = AccessibilityFlagLedger()
        _ = ledger.expose(2, isChromiumBrowser: false, at: start) { _ in nil }
        _ = ledger.expose(1, isChromiumBrowser: true, at: start) { _ in false }
        let taken = ledger.takeAll(screenReaderRuns: false)
        #expect(taken == [
            Setting(process: 1, flag: .manualAccessibility),
            Setting(process: 1, flag: .enhancedUserInterface),
            Setting(process: 2, flag: .manualAccessibility),
        ])
        let takenAgain = ledger.takeAll(screenReaderRuns: false)
        #expect(takenAgain.isEmpty)
    }

    @Test func anAppLeftForLongIsGivenBackAndOneInUseIsNot() {
        var ledger = AccessibilityFlagLedger()
        _ = ledger.expose(1, isChromiumBrowser: false, at: start) { _ in false }
        _ = ledger.expose(2, isChromiumBrowser: false, at: start) { _ in false }
        ledger.inUse([2], at: start + .seconds(299))
        let early = ledger.takeIdle(at: start + .seconds(299), screenReaderRuns: false)
        #expect(early.isEmpty)
        let idle = ledger.takeIdle(at: start + .seconds(300), screenReaderRuns: false)
        #expect(idle == [Setting(process: 1, flag: .manualAccessibility)])
        let rest = ledger.takeAll(screenReaderRuns: false)
        #expect(rest == [Setting(process: 2, flag: .manualAccessibility)])
    }

    @Test func anAppGivenBackIsAskedAgainWhenItReturns() {
        var ledger = AccessibilityFlagLedger()
        _ = ledger.expose(1, isChromiumBrowser: false, at: start) { _ in false }
        _ = ledger.takeIdle(at: start + .seconds(400), screenReaderRuns: false)
        let asked = ledger.expose(1, isChromiumBrowser: false, at: start + .seconds(500)) { _ in false }
        #expect(asked == [.manualAccessibility])
    }

    @Test func aScreenReaderStartedSinceKeepsTheSwitches() {
        var ledger = AccessibilityFlagLedger()
        _ = ledger.expose(1, isChromiumBrowser: true, at: start) { _ in false }
        let taken = ledger.takeAll(screenReaderRuns: true)
        #expect(taken.isEmpty)
        let later = ledger.takeAll(screenReaderRuns: false)
        #expect(later.isEmpty)
    }
}
