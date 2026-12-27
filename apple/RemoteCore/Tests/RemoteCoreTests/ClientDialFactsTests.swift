import Foundation
import Testing

@testable import RemoteCore

@Suite("What a session's one dial was told")
struct ClientDialFactsTests {
    @Test func aSessionThatHasNotDialledStandsOnTheRelayWithNothingMeasured() {
        let facts = ClientSession.DialFacts()
        #expect(facts.path == .relay)
        #expect(facts.pairingHostID == nil)
        #expect(facts.millisecondsToReady == nil)
    }

    @Test func theTimeToReadyRunsFromTheDial() {
        var facts = ClientSession.DialFacts(to: .address(host: "10.0.0.2", port: 51515), at: 100)
        #expect(facts.millisecondsToReady == nil, "a time to ready was reported before the session was ready")
        facts.reachedReady(at: 100.4321)
        #expect(facts.millisecondsToReady == 432)
    }

    @Test func aTimeToReadyIsNotInventedForASessionThatNeverDialled() {
        var facts = ClientSession.DialFacts()
        facts.reachedReady(at: 5)
        #expect(facts.millisecondsToReady == nil)
    }

    @Test func onlyAFirstPairingRemembersWhichMacWasDialled() {
        let entitlement = RelayEntitlement()
        #expect(ClientSession.DialFacts(to: .relayPairing(hostID: "mac-1", name: "Mac", entitlement: entitlement), at: 0).pairingHostID == "mac-1")
        #expect(ClientSession.DialFacts(to: .relay(hostID: "mac-1", name: "Mac", entitlement: entitlement), at: 0).pairingHostID == nil)
        #expect(ClientSession.DialFacts(to: .tailnet(hostID: "mac-1", name: "Mac", host: "100.64.0.2", port: 51515), at: 0).pairingHostID == nil)
    }

    @Test func theDialledPathIsTheOneTheTargetStartsOn() {
        let entitlement = RelayEntitlement()
        #expect(ClientSession.DialFacts(to: .relay(hostID: "mac-1", name: "Mac", entitlement: entitlement), at: 0).path == .relay)
        #expect(ClientSession.DialFacts(to: .tailnet(hostID: "mac-1", name: "Mac", host: "100.64.0.2", port: 51515), at: 0).path == .tailnet)
        #expect(ClientSession.DialFacts(to: .address(host: "100.64.0.2", port: 51515), at: 0).path == .tailnet)
        #expect(ClientSession.DialFacts(to: .address(host: "203.0.113.9", port: 51515), at: 0).path == .punched)
    }
}
