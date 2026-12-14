import RemoteCore
import Testing

@testable import PeeringKit

struct PreAuthAdmissionRelayedTests {
    private func relayed(_ count: Int) -> [String] {
        (0..<count).map { "\(PreAuthAdmission.relayedAddressPrefix)\($0)" }
    }

    @Test func aPinnedKeyIsAdmittedEvenWhenTheTotalIsFull() {
        let strangers = (0..<PreAuthAdmission.maximumInTotal).map { "10.0.0.\($0)" }
        #expect(PreAuthAdmission.decide(unauthenticatedAddresses: strangers, newAddress: "10.0.1.1") == .tooManyInTotal)
        #expect(PreAuthAdmission.decide(unauthenticatedAddresses: strangers, newAddress: "10.0.1.1", presentsPinnedKey: true) == .admit)
    }

    @Test func aPinnedKeyIsAdmittedEvenWhenItsAddressIsAtTheCap() {
        let existing = ["10.0.0.2", "10.0.0.2"]
        #expect(PreAuthAdmission.decide(unauthenticatedAddresses: existing, newAddress: "10.0.0.2", presentsPinnedKey: true) == .admit)
    }

    @Test func aPinnedKeyIsAdmittedEvenWhenTheRelayAllowanceIsFull() {
        let existing = relayed(PreAuthAdmission.maximumRelayed)
        #expect(PreAuthAdmission.decide(unauthenticatedAddresses: existing, newAddress: "relay-new", presentsPinnedKey: true) == .admit)
    }

    @Test func aFifthRelayedStrangerIsRefusedWhileTheTotalHasRoom() {
        let existing = relayed(PreAuthAdmission.maximumRelayed)
        #expect(PreAuthAdmission.decide(unauthenticatedAddresses: existing, newAddress: "relay-new") == .tooManyRelayed)
    }

    @Test func relayedStrangersBelowTheCapAreAdmitted() {
        let existing = relayed(PreAuthAdmission.maximumRelayed - 1)
        #expect(PreAuthAdmission.decide(unauthenticatedAddresses: existing, newAddress: "relay-new") == .admit)
    }

    @Test func relayedStrangersDoNotUseUpTheLocalNetworksRoom() {
        let existing = relayed(PreAuthAdmission.maximumRelayed)
        #expect(PreAuthAdmission.decide(unauthenticatedAddresses: existing, newAddress: "192.168.1.5") == .admit)
    }

    @Test func localStrangersDoNotUseUpTheRelayAllowance() {
        let existing = (0..<PreAuthAdmission.maximumRelayed).map { "192.168.1.\($0)" }
        #expect(PreAuthAdmission.decide(unauthenticatedAddresses: existing, newAddress: "relay-new") == .admit)
    }

    @Test func aFullTotalIsReportedBeforeTheRelayAllowance() {
        let existing = relayed(PreAuthAdmission.maximumInTotal)
        #expect(PreAuthAdmission.decide(unauthenticatedAddresses: existing, newAddress: "relay-new") == .tooManyInTotal)
    }

    @Test func theFrameCapBeforeReadyIsTheDecodersLimitForAnUnprovenPeer() {
        #expect(PreAuthAdmission.maximumFrameBeforeReady == FrameDecoder.unprovenPeerFrameLimit)
        #expect(PreAuthAdmission.maximumFrameBeforeReady > 0)
    }
}
