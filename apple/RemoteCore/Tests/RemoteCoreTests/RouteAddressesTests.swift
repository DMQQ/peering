import Testing

@testable import RemoteCore

@Suite("Route addresses: the facts come from the same addresses the dial uses")
struct RouteAddressesTests {
    private func addresses(local: Bool = false) -> RouteAddresses {
        RouteAddresses(hostID: RouteSamples.hostID, name: RouteSamples.name, phoneOnLocalNetwork: local)
    }

    @Test("with nothing known, every fact is false")
    func emptyAddresses() {
        let facts = addresses().facts
        #expect(!facts.phoneOnLocalNetwork && !facts.macListedOnBonjour && !facts.hasRememberedLANAddress)
        #expect(!facts.hasHotspotAddress && !facts.hasTailnetAddress && !facts.relayAllowed)
    }

    @Test("each address sets exactly its own fact")
    func eachAddressSetsItsFact() {
        var known = RouteAddresses(hostID: RouteSamples.hostID, name: RouteSamples.name, phoneOnLocalNetwork: false, bonjourHost: RouteSamples.serviceHost)
        #expect(known.facts == RouteFacts(phoneOnLocalNetwork: false, macListedOnBonjour: true, hasRememberedLANAddress: false, hasHotspotAddress: false, hasTailnetAddress: false, relayAllowed: false))
        known = RouteAddresses(hostID: RouteSamples.hostID, name: RouteSamples.name, phoneOnLocalNetwork: false, rememberedLANHost: RouteSamples.serviceHost)
        #expect(known.facts.hasRememberedLANAddress && !known.facts.macListedOnBonjour)
        known = addresses()
        known.hotspotAddress = RouteSamples.hotspotAddress
        #expect(known.facts.hasHotspotAddress && !known.facts.hasTailnetAddress)
        known = addresses()
        known.tailnetAddress = RouteSamples.tailnetAddress
        #expect(known.facts.hasTailnetAddress && !known.facts.hasHotspotAddress)
        known = addresses()
        known.relay = RouteSamples.relay
        #expect(known.facts.relayAllowed)
        #expect(addresses(local: true).facts.phoneOnLocalNetwork)
    }

    @Test("a Bonjour or remembered entry for another Mac is dropped, so it is never dialled as this one")
    func entriesForAnotherMacAreDropped() {
        let other = DiscoveredHost(
            id: "another-mac", name: "Another", endpoint: RouteSamples.serviceHost.endpoint,
            protocolVersion: ProtocolInfo.version, interfaceCount: 1
        )
        let known = RouteAddresses(
            hostID: RouteSamples.hostID, name: RouteSamples.name, phoneOnLocalNetwork: true,
            bonjourHost: other, rememberedLANHost: other
        )
        #expect(known.bonjourHost == nil)
        #expect(known.rememberedLANHost == nil)
        #expect(!known.offers(.lan))
    }

    @Test("a hotspot address that does not parse is no hotspot address, so the planner never picks it")
    func malformedHotspotIsAbsent() {
        var known = addresses()
        known.hotspotAddress = RouteSamples.malformedAddress
        #expect(!known.facts.hasHotspotAddress)
        #expect(known.hotspotHost == nil)
    }

    @Test("a Tailscale address that does not parse is no Tailscale address")
    func malformedTailnetIsAbsent() {
        var known = addresses()
        known.tailnetAddress = RouteSamples.malformedAddress
        #expect(!known.facts.hasTailnetAddress)
        #expect(known.tailnetTarget == nil)
    }

    @Test("the hotspot host is the Mac's own ID and name at the announced address and port")
    func hotspotHostShape() throws {
        var known = addresses()
        known.hotspotAddress = RouteSamples.hotspotAddress
        let host = try #require(known.hotspotHost)
        #expect(host.id == RouteSamples.hostID)
        #expect(host.name == RouteSamples.name)
        #expect(routeDescription(.discovered(host)) == "lan 172.20.10.2:51515")
    }

    @Test("the Tailscale target is the Mac's own ID at the announced address and port")
    func tailnetTargetShape() {
        var known = addresses()
        known.tailnetAddress = RouteSamples.tailnetAddress
        #expect(routeDescription(known.tailnetTarget) == "tailnet 100.96.94.121:51515")
    }
}
