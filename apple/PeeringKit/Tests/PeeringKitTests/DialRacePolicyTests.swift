import Testing
@testable import PeeringKit

struct DialRacePolicyTests {
    @Test func theLANWinsTheMomentItIsReady() {
        #expect(DialRacePolicy.winner(ready: [.lan], failed: [], relayReadyFor: nil) == .lan)
    }

    @Test func theLANBeatsARelayThatGotThereFirst() {
        #expect(DialRacePolicy.winner(ready: [.lan, .relay], failed: [], relayReadyFor: 0.3) == .lan)
    }

    @Test func aReadyRelayWaitsForALANStillDialling() {
        #expect(DialRacePolicy.winner(ready: [.relay], failed: [], relayReadyFor: 0.1) == nil)
    }

    @Test func aReadyRelayWinsOnceTheGraceRunsOut() {
        #expect(DialRacePolicy.winner(ready: [.relay], failed: [], relayReadyFor: DialRacePolicy.lanGrace) == .relay)
    }

    @Test func aReadyRelayWinsAtOnceWhenTheLANFailed() {
        #expect(DialRacePolicy.winner(ready: [.relay], failed: [.lan], relayReadyFor: 0) == .relay)
    }

    @Test func nothingWinsBeforeAnythingIsReady() {
        #expect(DialRacePolicy.winner(ready: [], failed: [], relayReadyFor: nil) == nil)
    }

    @Test func aTailscaleDialWinsLikeTheLAN() {
        #expect(DialRacePolicy.winner(ready: [.direct, .relay], failed: [], relayReadyFor: 0.3) == .direct)
    }

    @Test func aReadyRelayWaitsForATailscaleDialStillDialling() {
        #expect(DialRacePolicy.winner(ready: [.relay], failed: [], relayReadyFor: 0.1) == nil)
    }

    @Test func aReadyRelayWinsAtOnceWhenTheTailscaleDialFailed() {
        #expect(DialRacePolicy.winner(ready: [.relay], failed: [.direct], relayReadyFor: 0) == .relay)
    }

    @Test func aTailscaleDialStillWinsWhenTheRelayRefused() {
        #expect(DialRacePolicy.winner(ready: [.direct], failed: [.relay], relayReadyFor: nil) == .direct)
    }
}
