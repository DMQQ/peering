import Testing

@testable import PeeringKit

@Suite("A Stop and a quit end the server's input for good, and the last client leaving does not")
struct SessionEffectsInputEndingTests {
    /// The server stays up, and the next phone's input has to get through.
    @Test func theLastClientLeavingLeavesInputOpenForTheNextOne() {
        #expect(!SessionEffects.EndReason.lastClientLeft.endsInput)
    }

    @Test func aStopEndsInput() {
        #expect(SessionEffects.EndReason.hostStopped.endsInput)
    }

    /// A quit leaves the server and its sessions running to the end of the process, seconds after the release.
    @Test func aQuitEndsInput() {
        #expect(SessionEffects.EndReason.quit.endsInput)
    }

    /// The ending that is true of input is the one that also lets go of what is down with nobody listed: a key can be down before the main actor has heard of its phone's connect.
    @Test func everyEndingThatLetsGoOfUnlistedInputAlsoEndsIt() {
        for reason in SessionEffects.EndReason.allCases where SessionEffects().toUndo(for: reason).contains(.heldInput) {
            #expect(reason.endsInput, "\(reason) releases input nobody listed but lets more through after")
        }
    }
}
