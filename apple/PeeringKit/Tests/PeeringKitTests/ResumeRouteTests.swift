import Testing

@testable import PeeringKit

@Suite struct ResumeRouteTests {
    private func reach(
        lan: Bool = true, relay: Bool = false, tailnet: Bool = false, visible: Bool = false, remembered: Bool = false
    ) -> ResumeRoute.Reach {
        ResumeRoute.Reach(lanReachable: lan, relayAllowed: relay, hasTailnetAddress: tailnet, macVisibleOnLAN: visible, hasRememberedLANAddress: remembered)
    }

    @Test func onCellularATailnetAddressLeadsAndTheRelayRacesItWhenAllowed() {
        #expect(ResumeRoute.choose(reach(lan: false, relay: true, tailnet: true)) == .tailnet(racingRelay: true))
        #expect(ResumeRoute.choose(reach(lan: false, relay: false, tailnet: true)) == .tailnet(racingRelay: false))
    }

    @Test func onCellularWithoutTailscaleTheRelayIsDialledAloneEvenWithARememberedLANAddress() {
        #expect(ResumeRoute.choose(reach(lan: false, relay: true, visible: true, remembered: true)) == .relay)
    }

    @Test func onWiFiTheLANIsTriedBeforeTailscale() {
        #expect(ResumeRoute.choose(reach(lan: true, relay: true, tailnet: true, visible: true)) == .discoveredLAN)
        #expect(ResumeRoute.choose(reach(lan: true, relay: true, tailnet: true, remembered: true)) == .rememberedLAN(racingRelay: true))
    }

    @Test func aMacListedOnBonjourBeatsItsRememberedAddress() {
        #expect(ResumeRoute.choose(reach(visible: true, remembered: true)) == .discoveredLAN)
    }

    @Test func theRememberedAddressRacesTheRelayOnlyWhenTheRelayIsAllowed() {
        #expect(ResumeRoute.choose(reach(relay: true, remembered: true)) == .rememberedLAN(racingRelay: true))
        #expect(ResumeRoute.choose(reach(relay: false, remembered: true)) == .rememberedLAN(racingRelay: false))
    }

    @Test func onAnotherWiFiAMacKnownOnlyByItsTailnetAddressIsDialledThere() {
        #expect(ResumeRoute.choose(reach(lan: true, tailnet: true)) == .tailnet(racingRelay: false))
        #expect(ResumeRoute.choose(reach(lan: true, relay: true, tailnet: true)) == .tailnet(racingRelay: true))
    }

    @Test func withNoLANAddressTheRelayIsTheFallback() {
        #expect(ResumeRoute.choose(reach(relay: true)) == .relay)
    }

    @Test func aLANOnlyMacThatIsNotHereYetIsWaitedFor() {
        #expect(ResumeRoute.choose(reach()) == .wait)
        #expect(ResumeRoute.choose(reach(lan: false)) == .wait)
    }

    @Test func comingToTheFrontCutsTheWaitOnlyWhenSomethingIsDialable() {
        #expect(!ResumeRoute.canDialWithoutWaiting(reach()))
        #expect(!ResumeRoute.canDialWithoutWaiting(reach(lan: false)))
        #expect(ResumeRoute.canDialWithoutWaiting(reach(remembered: true)))
        #expect(ResumeRoute.canDialWithoutWaiting(reach(lan: false, tailnet: true)))
        #expect(ResumeRoute.canDialWithoutWaiting(reach(relay: true)))
    }

    @Test func everyChoiceOtherThanWaitingIsSomethingTheEarlyExitAgreesIsDialable() {
        for bits in 0..<32 {
            let candidate = reach(lan: bits & 1 != 0, relay: bits & 2 != 0, tailnet: bits & 4 != 0, visible: bits & 8 != 0, remembered: bits & 16 != 0)
            let dialable = ResumeRoute.canDialWithoutWaiting(candidate)
            #expect((ResumeRoute.choose(candidate) != .wait) == dialable, "\(candidate)")
        }
    }
}
