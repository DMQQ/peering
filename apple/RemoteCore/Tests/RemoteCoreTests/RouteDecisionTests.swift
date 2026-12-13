import Testing

@testable import RemoteCore

@Suite("Route decision: the one way the app gets a route")
struct RouteDecisionTests {
    private func onHotspot(remembered: Bool = true) -> RouteAddresses {
        RouteAddresses(
            hostID: RouteSamples.hostID, name: RouteSamples.name, phoneOnLocalNetwork: false,
            rememberedLANHost: remembered ? RouteSamples.serviceHost : nil,
            hotspotAddress: RouteSamples.hotspotAddress,
            tailnetAddress: RouteSamples.tailnetAddress,
            relay: RouteSamples.relay
        )
    }

    @Test("the decision carries the plan and the dial for that same plan")
    func planAndDialTogether() {
        let decision = onHotspot().decide(.automatic, timeouts: RouteSamples.timeouts)
        #expect(decision.plan == .lan(.hotspot, racingRelay: true))
        #expect(routeDescription(decision.dial?.target) == "lan 172.20.10.2:51515")
        #expect(decision.intent == .automatic)
    }

    @Test("a decision taken from a copy is not changed by later edits to the addresses")
    func snapshotIsFixed() {
        var addresses = onHotspot()
        let decision = addresses.decide(.automatic, timeouts: RouteSamples.timeouts)
        addresses.hotspotAddress = nil
        #expect(routeDescription(decision.dial?.target) == "lan 172.20.10.2:51515")
    }

    @Test("a paired Mac nothing reaches is waited for, with nothing dialled")
    func waits() {
        let nothing = RouteAddresses(hostID: RouteSamples.hostID, name: RouteSamples.name, phoneOnLocalNetwork: false)
        let decision = nothing.decide(.automatic, timeouts: RouteSamples.timeouts)
        #expect(decision.waitsForTheMac)
        #expect(decision.dial == nil)
    }

    @Test("an explicit choice that cannot be dialled is not a wait")
    func unavailableIsNotWait() {
        let nothing = RouteAddresses(hostID: RouteSamples.hostID, name: RouteSamples.name, phoneOnLocalNetwork: false)
        let decision = nothing.decide(.lan, timeouts: RouteSamples.timeouts)
        #expect(decision.plan == .unavailable)
        #expect(!decision.waitsForTheMac)
    }

    @Test("only a remote route holds for the first Bonjour sweep")
    func sweepHold() {
        let lan = onHotspot().decide(.automatic, timeouts: RouteSamples.timeouts)
        let relay = onHotspot().decide(.relay, timeouts: RouteSamples.timeouts)
        #expect(!lan.holdsForFirstBonjourSweep(millisecondsSinceLaunch: 10, sweepMilliseconds: 900))
        #expect(relay.holdsForFirstBonjourSweep(millisecondsSinceLaunch: 10, sweepMilliseconds: 900))
        #expect(!relay.holdsForFirstBonjourSweep(millisecondsSinceLaunch: 900, sweepMilliseconds: 900))
    }

    @Test("the log line names the intent, the plan and the facts")
    func logLine() {
        let line = onHotspot().decide(.automatic, timeouts: RouteSamples.timeouts).logLine
        #expect(line.hasPrefix("route automatic → lan(RemoteCore.LANAddressSource.hotspot, racingRelay: true)"))
        #expect(line.contains("hasHotspotAddress: true"))
    }

    @Test("a LAN session on the hotspot keeps its network; on plain cellular it does not")
    func lanSessionNetwork() {
        #expect(onHotspot().lanSessionHasItsNetwork)
        var cellular = onHotspot()
        cellular.hotspotAddress = nil
        #expect(!cellular.lanSessionHasItsNetwork)
    }
}

@Suite("Route decision over every combination of addresses")
struct RouteDecisionTableTests {
    @Test("the menu offers an intent exactly when deciding it dials something", arguments: RouteIntegrationTests.everyCombination)
    func menuAgreesWithDial(_ addresses: RouteAddresses) {
        for intent in [RouteIntent.lan, .relay, .tailnet] {
            let decision = addresses.decide(intent, timeouts: RouteSamples.timeouts)
            #expect(addresses.offers(intent) == (decision.dial != nil), "\(intent): offered \(addresses.offers(intent)), plan \(decision.plan)")
        }
    }

    @Test("a session may redial now exactly when the automatic decision dials something", arguments: RouteIntegrationTests.everyCombination)
    func redialAgreesWithDial(_ addresses: RouteAddresses) {
        #expect(addresses.canDialNow == (addresses.decide(.automatic, timeouts: RouteSamples.timeouts).dial != nil))
    }
}
