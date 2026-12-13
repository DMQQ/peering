import Foundation
import Testing

@testable import RemoteCore

@Suite("Route dialer: each plan dials what it says")
struct RouteDialerTests {
    private var everything: RouteAddresses {
        RouteAddresses(
            hostID: RouteSamples.hostID, name: RouteSamples.name, phoneOnLocalNetwork: true,
            bonjourHost: RouteSamples.lanHost("192.168.1.20", port: 51515),
            rememberedLANHost: RouteSamples.serviceHost,
            hotspotAddress: RouteSamples.hotspotAddress,
            tailnetAddress: RouteSamples.tailnetAddress,
            relay: RouteSamples.relay
        )
    }

    private func dial(_ plan: RoutePlan, _ addresses: RouteAddresses? = nil) -> RouteDial? {
        RouteDialer.dial(for: plan, addresses ?? everything, timeouts: RouteSamples.timeouts)
    }

    @Test("a Bonjour LAN plan dials the listing with the full timeout")
    func bonjour() {
        let made = dial(.lan(.bonjour, racingRelay: false))
        #expect(routeDescription(made?.target) == "lan 192.168.1.20:51515")
        #expect(made?.timeout == RouteSamples.timeouts.current)
        #expect(made?.racingRelay == nil)
    }

    @Test("a hotspot plan dials the hotspot address with the short timeout")
    func hotspot() {
        let made = dial(.lan(.hotspot, racingRelay: false))
        #expect(routeDescription(made?.target) == "lan 172.20.10.2:51515")
        #expect(made?.timeout == RouteSamples.timeouts.possiblyStale)
    }

    @Test("a remembered plan dials the remembered entry with the short timeout")
    func remembered() {
        let made = dial(.lan(.remembered, racingRelay: false))
        #expect(routeDescription(made?.target) == "lan service Route Mac")
        #expect(made?.timeout == RouteSamples.timeouts.possiblyStale)
    }

    @Test("racing puts the relay behind a LAN or Tailscale dial, and only then")
    func racing() {
        #expect(routeDescription(dial(.lan(.hotspot, racingRelay: true))?.racingRelay) == "relay")
        #expect(routeDescription(dial(.tailnet(racingRelay: true))?.racingRelay) == "relay")
        #expect(dial(.tailnet(racingRelay: false))?.racingRelay == nil)
    }

    @Test("a Tailscale plan dials the Tailscale address with the full timeout")
    func tailnet() {
        let made = dial(.tailnet(racingRelay: false))
        #expect(routeDescription(made?.target) == "tailnet 100.96.94.121:51515")
        #expect(made?.timeout == RouteSamples.timeouts.current)
    }

    @Test("a relay plan dials the relay alone")
    func relay() {
        let made = dial(.relay)
        #expect(routeDescription(made?.target) == "relay")
        #expect(made?.racingRelay == nil)
    }

    @Test("waiting and unavailable dial nothing")
    func nothing() {
        #expect(dial(.wait) == nil)
        #expect(dial(.unavailable) == nil)
    }

    @Test("killed and reopened on the hotspot: the dial is the hotspot address racing the relay, not Tailscale")
    func relaunchOnHotspotAsLogged() {
        let seen = RouteAddresses(
            hostID: RouteSamples.hostID, name: RouteSamples.name, phoneOnLocalNetwork: false,
            rememberedLANHost: RouteSamples.serviceHost,
            hotspotAddress: RouteSamples.hotspotAddress,
            tailnetAddress: RouteSamples.tailnetAddress,
            relay: RouteSamples.relay
        )
        let made = dial(RouteDialer.plan(.automatic, seen), seen)
        #expect(routeDescription(made?.target) == "lan 172.20.10.2:51515")
        #expect(routeDescription(made?.racingRelay) == "relay")
    }

    @Test("the menu's Relay choice dials the relay even with Tailscale on file")
    func explicitRelayIsRelay() {
        #expect(routeDescription(dial(RouteDialer.plan(.relay, everything))?.target) == "relay")
    }
}

@Suite("Route planner and dialer together, over every combination of addresses")
struct RouteIntegrationTests {
    static var everyCombination: [RouteAddresses] {
        var all: [RouteAddresses] = []
        let addressVariants: [String?] = [nil, RouteSamples.hotspotAddress, RouteSamples.malformedAddress]
        let tailnetVariants: [String?] = [nil, RouteSamples.tailnetAddress, RouteSamples.malformedAddress]
        for local in [false, true] {
            for bonjour in [nil, RouteSamples.lanHost("192.168.1.20", port: 51515)] {
                for remembered in [nil, RouteSamples.serviceHost] {
                    for hotspot in addressVariants {
                        for tailnet in tailnetVariants {
                            for relay in [nil, RouteSamples.relay] {
                                all.append(RouteAddresses(
                                    hostID: RouteSamples.hostID, name: RouteSamples.name, phoneOnLocalNetwork: local,
                                    bonjourHost: bonjour, rememberedLANHost: remembered,
                                    hotspotAddress: hotspot, tailnetAddress: tailnet, relay: relay
                                ))
                            }
                        }
                    }
                }
            }
        }
        return all
    }

    @Test("whatever the planner picks, the dialer can dial; whatever it refuses, nothing is dialled", arguments: everyCombination)
    func plannerNeverPicksAnUndialableRoute(_ addresses: RouteAddresses) {
        for intent in RouteIntent.allCases {
            let plan = RouteDialer.plan(intent, addresses)
            let made = RouteDialer.dial(for: plan, addresses, timeouts: RouteSamples.timeouts)
            switch plan {
            case .wait, .unavailable: #expect(made == nil, "\(intent) planned \(plan) yet dialled")
            default: #expect(made != nil, "\(intent) planned \(plan) with nothing to dial")
            }
        }
    }

    @Test("the dial goes the way the plan says", arguments: everyCombination)
    func dialMatchesPlan(_ addresses: RouteAddresses) {
        for intent in RouteIntent.allCases {
            let plan = RouteDialer.plan(intent, addresses)
            let route = routeDescription(RouteDialer.dial(for: plan, addresses, timeouts: RouteSamples.timeouts)?.target)
            switch plan {
            case .lan: #expect(route.hasPrefix("lan"))
            case .tailnet: #expect(route.hasPrefix("tailnet"))
            case .relay: #expect(route == "relay")
            case .wait, .unavailable: #expect(route == "nothing")
            }
        }
    }

    @Test("an explicit choice never dials another route", arguments: everyCombination)
    func explicitChoiceStaysOnItsRoute(_ addresses: RouteAddresses) {
        let expected: [RouteIntent: String] = [.lan: "lan", .relay: "relay", .tailnet: "tailnet"]
        for (intent, prefix) in expected {
            let made = RouteDialer.dial(for: RouteDialer.plan(intent, addresses), addresses, timeouts: RouteSamples.timeouts)
            guard let made else { continue }
            #expect(routeDescription(made.target).hasPrefix(prefix))
            #expect(made.racingRelay == nil)
        }
    }
}
