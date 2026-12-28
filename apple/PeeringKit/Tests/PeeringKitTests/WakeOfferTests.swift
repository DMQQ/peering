import PeeringKit
import Testing

struct WakeOfferTests {
    @Test func aMacWithAnAddressThatCannotBeReachedIsOfferedAWake() {
        #expect(WakeOffer(hasAddress: true, isReachable: false) == .offered)
    }

    @Test func aMacThatIsUpNeedsNoWake() {
        #expect(WakeOffer(hasAddress: true, isReachable: true) == .alreadyAwake)
    }

    @Test func withoutAnAddressThereIsNothingToWakeWhateverTheMacsState() {
        #expect(WakeOffer(hasAddress: false, isReachable: false) == .noAddressYet)
        #expect(WakeOffer(hasAddress: false, isReachable: true) == .noAddressYet)
    }
}
