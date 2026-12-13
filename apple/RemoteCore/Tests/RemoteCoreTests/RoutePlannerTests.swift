import Testing

@testable import RemoteCore

private func facts(
    local: Bool = false, bonjour: Bool = false, remembered: Bool = false,
    hotspot: Bool = false, tailnet: Bool = false, relay: Bool = false
) -> RouteFacts {
    RouteFacts(
        phoneOnLocalNetwork: local, macListedOnBonjour: bonjour, hasRememberedLANAddress: remembered,
        hasHotspotAddress: hotspot, hasTailnetAddress: tailnet, relayAllowed: relay
    )
}

@Suite("Route planner: each rule on its own")
struct RoutePlannerRuleTests {
    @Test("Bonjour counts on a local network")
    func bonjourOnLocalNetwork() {
        #expect(RoutePlanner.canUseBonjour(facts(local: true, bonjour: true)))
    }

    @Test("Bonjour counts on the phone's own hotspot")
    func bonjourOnHotspot() {
        #expect(RoutePlanner.canUseBonjour(facts(bonjour: true, hotspot: true)))
    }

    @Test("a Bonjour listing counts on cellular too, so tapping a listed Mac to pair it always dials it")
    func bonjourOnCellular() {
        #expect(RoutePlanner.canUseBonjour(facts(bonjour: true)))
    }

    @Test("no listing, no Bonjour route")
    func noListing() {
        #expect(!RoutePlanner.canUseBonjour(facts(local: true)))
    }

    @Test("the hotspot address counts while the phone reports cellular")
    func hotspotOnCellular() {
        #expect(RoutePlanner.canUseHotspot(facts(hotspot: true)))
    }

    @Test("the hotspot address does not count once the phone is on a local network")
    func hotspotOnLocalNetwork() {
        #expect(!RoutePlanner.canUseHotspot(facts(local: true, hotspot: true)))
    }

    @Test("a remembered LAN address counts on a local network")
    func rememberedOnLocalNetwork() {
        #expect(RoutePlanner.canUseRememberedAddress(facts(local: true, remembered: true)))
    }

    @Test("a remembered LAN address never counts from cellular")
    func rememberedOnCellular() {
        #expect(!RoutePlanner.canUseRememberedAddress(facts(remembered: true)))
    }

    @Test("the LAN source prefers Bonjour, then the hotspot, then a remembered address")
    func lanSourceOrder() {
        #expect(RoutePlanner.lanSource(facts(bonjour: true, hotspot: true)) == .bonjour)
        #expect(RoutePlanner.lanSource(facts(remembered: true, hotspot: true)) == .hotspot)
        #expect(RoutePlanner.lanSource(facts(local: true, remembered: true)) == .remembered)
        #expect(RoutePlanner.lanSource(facts(tailnet: true, relay: true)) == nil)
    }
}

@Suite("Route planner: the cases seen on device")
struct RoutePlannerDeviceCaseTests {
    @Test("killed and reopened on the hotspot: the hotspot address, not Tailscale")
    func relaunchOnHotspot() {
        let seen = facts(remembered: true, hotspot: true, tailnet: true, relay: true)
        #expect(RoutePlanner.plan(.automatic, seen) == .lan(.hotspot, racingRelay: true))
    }

    @Test("the menu offers LAN on the hotspot when the Mac has stopped advertising")
    func menuOffersLANOnHotspot() {
        #expect(RoutePlanner.isAvailable(.lan, facts(hotspot: true, relay: true)))
    }

    @Test("an explicit relay choice is a relay dial, never Tailscale")
    func explicitRelayStaysRelay() {
        #expect(RoutePlanner.plan(.relay, facts(tailnet: true, relay: true)) == .relay)
    }

    @Test("away from home on cellular with Tailscale: Tailscale racing the relay")
    func awayWithTailnet() {
        #expect(RoutePlanner.plan(.automatic, facts(remembered: true, tailnet: true, relay: true)) == .tailnet(racingRelay: true))
    }

    @Test("at home on Wi-Fi with the Mac listed: LAN by Bonjour racing the relay")
    func homeWiFi() {
        #expect(RoutePlanner.plan(.automatic, facts(local: true, bonjour: true, tailnet: true, relay: true)) == .lan(.bonjour, racingRelay: true))
    }
}

@Suite("Route planner: every combination of facts")
struct RoutePlannerTableTests {
    private static var everyCombination: [RouteFacts] {
        (0..<64).map { bits in
            facts(
                local: bits & 1 != 0, bonjour: bits & 2 != 0, remembered: bits & 4 != 0,
                hotspot: bits & 8 != 0, tailnet: bits & 16 != 0, relay: bits & 32 != 0
            )
        }
    }

    @Test("automatic never returns unavailable, and waits only when no route exists", arguments: everyCombination)
    func automaticIsTotal(_ seen: RouteFacts) {
        let plan = RoutePlanner.plan(.automatic, seen)
        let anyRoute = RoutePlanner.lanSource(seen) != nil || seen.hasTailnetAddress || seen.relayAllowed
        #expect(plan != .unavailable)
        #expect((plan == .wait) == !anyRoute)
    }

    @Test("an explicit choice never waits and never races", arguments: everyCombination)
    func explicitChoicesNeverWaitOrRace(_ seen: RouteFacts) {
        for intent in [RouteIntent.lan, .relay, .tailnet] {
            let plan = RoutePlanner.plan(intent, seen)
            #expect(plan != .wait)
            if case .lan(_, let racing) = plan { #expect(!racing) }
            if case .tailnet(let racing) = plan { #expect(!racing) }
        }
    }

    @Test("automatic takes LAN whenever the LAN menu item is offered", arguments: everyCombination)
    func automaticAgreesWithTheLANMenu(_ seen: RouteFacts) {
        guard RoutePlanner.isAvailable(.lan, seen) else { return }
        guard case .lan = RoutePlanner.plan(.automatic, seen) else {
            Issue.record("menu offers LAN but automatic does not take it")
            return
        }
    }

    @Test("a race with the relay happens exactly when the relay is allowed", arguments: everyCombination)
    func racesOnlyWithRelay(_ seen: RouteFacts) {
        switch RoutePlanner.plan(.automatic, seen) {
        case .lan(_, let racing), .tailnet(let racing): #expect(racing == seen.relayAllowed)
        default: break
        }
    }

    @Test("dialling now is allowed exactly when automatic has a route", arguments: everyCombination)
    func canDialNowMatchesAutomatic(_ seen: RouteFacts) {
        #expect(RoutePlanner.canDialNow(seen) == (RoutePlanner.plan(.automatic, seen) != .wait))
    }
}

@Suite("Route planner: the first Bonjour sweep after launch")
struct RoutePlannerSweepTests {
    private let sweep = 900.0

    @Test("a remote route waits while the launch is younger than the sweep")
    func remoteWaits() {
        #expect(RoutePlanner.waitsForFirstBonjourSweep(.relay, millisecondsSinceLaunch: 100, sweepMilliseconds: sweep))
        #expect(RoutePlanner.waitsForFirstBonjourSweep(.tailnet(racingRelay: true), millisecondsSinceLaunch: 100, sweepMilliseconds: sweep))
    }

    @Test("a LAN route never waits")
    func lanDialsAtOnce() {
        #expect(!RoutePlanner.waitsForFirstBonjourSweep(.lan(.hotspot, racingRelay: true), millisecondsSinceLaunch: 100, sweepMilliseconds: sweep))
    }

    @Test("nothing waits once the sweep has had its time")
    func afterTheSweep() {
        #expect(!RoutePlanner.waitsForFirstBonjourSweep(.relay, millisecondsSinceLaunch: sweep, sweepMilliseconds: sweep))
    }

    @Test("a plan with nothing to dial does not schedule a retry")
    func nothingToDial() {
        #expect(!RoutePlanner.waitsForFirstBonjourSweep(.wait, millisecondsSinceLaunch: 100, sweepMilliseconds: sweep))
        #expect(!RoutePlanner.waitsForFirstBonjourSweep(.unavailable, millisecondsSinceLaunch: 100, sweepMilliseconds: sweep))
    }
}

@Suite("Route planner: keeping a LAN session")
struct RoutePlannerLANSessionTests {
    @Test("a LAN session keeps its network on Wi-Fi or cable")
    func localNetwork() {
        #expect(RoutePlanner.lanSessionHasItsNetwork(facts(local: true)))
    }

    @Test("a LAN session on the phone's own hotspot keeps its network while the phone reports cellular")
    func hotspot() {
        #expect(RoutePlanner.lanSessionHasItsNetwork(facts(hotspot: true)))
    }

    @Test("on plain cellular a LAN session has lost its network")
    func plainCellular() {
        #expect(!RoutePlanner.lanSessionHasItsNetwork(facts(remembered: true, tailnet: true, relay: true)))
    }
}
