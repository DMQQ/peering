import Testing

import RemoteCore
@testable import PeeringKit

@Suite("The phone follows the text focus of the app it is showing")
struct ViewedProcessTests {
    @Test func anApplicationSourceIsOwnedByItsProcess() {
        #expect(ViewedProcess.owning(.application(42), ownerOfWindow: { _ in nil }) == 42)
    }

    @Test func aWindowSourceIsOwnedByTheProcessThatOwnsTheWindow() {
        #expect(ViewedProcess.owning(.window(7), ownerOfWindow: { $0 == 7 ? 99 : nil }) == 99)
    }

    @Test func aWindowThatIsGoneIsOwnedByNobody() {
        #expect(ViewedProcess.owning(.window(7), ownerOfWindow: { _ in nil }) == nil)
    }

    @Test func aDisplayOrNothingRestrictsNoProcess() {
        #expect(ViewedProcess.owning(.display(1), ownerOfWindow: { _ in 5 }) == nil)
        #expect(ViewedProcess.owning(nil, ownerOfWindow: { _ in 5 }) == nil)
    }

    @Test func focusInAnotherAppIsNotAdmitted() {
        #expect(!ViewedProcess.admits(focusedProcess: 10, viewed: 20))
    }

    @Test func focusInTheViewedAppIsAdmitted() {
        #expect(ViewedProcess.admits(focusedProcess: 20, viewed: 20))
    }

    @Test func anyFocusIsAdmittedWhenNoAppIsViewed() {
        #expect(ViewedProcess.admits(focusedProcess: 10, viewed: nil))
    }
}
