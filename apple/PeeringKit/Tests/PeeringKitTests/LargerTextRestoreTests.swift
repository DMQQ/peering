import Testing

@testable import PeeringKit

struct LargerTextRestoreTests {
    @Test func aRestoredDisplayOwesNothing() {
        #expect(LargerTextRestore.outcome(restored: true, displayOnline: true) == .done)
    }

    @Test func aRestoreThatSucceededIsDoneEvenIfTheDisplayHasSinceLeft() {
        #expect(LargerTextRestore.outcome(restored: true, displayOnline: false) == .done)
    }

    @Test func aFailedRestoreOnADisplayStillOnlineKeepsTheRecord() {
        #expect(LargerTextRestore.outcome(restored: false, displayOnline: true) == .retryLater)
    }

    @Test func aFailedRestoreOnADisplayThatLeftHasNothingToRetryOn() {
        #expect(LargerTextRestore.outcome(restored: false, displayOnline: false) == .displayGone)
    }
}
