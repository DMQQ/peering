import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Where a session is")
struct SessionPathTests {
    @Test("a relayed session that moved onto the LAN is on the LAN, and still dialled through the relay")
    func movedOntoTheLAN() {
        let path = SessionPath(dialled: .relay, moved: .lan)
        #expect(path.isOnLAN)
        #expect(path.dialled == .relay)
        #expect(path.chipTitle == "LAN")
        #expect(path.usedDirectPath)
    }

    @Test("the chip names the dialled route and where the picture went", arguments: [
        (PathKind.ipv6, "RELAY·P2P"), (.forward, "RELAY·P2P"), (.punched, "RELAY·P2P"), (.tailnet, "RELAY·Tailscale"), (.relay, "RELAY"),
    ])
    func chip(moved: PathKind, title: String) {
        #expect(SessionPath(dialled: .relay, moved: moved).chipTitle == title)
    }

    @Test("a direct dial to a Tailscale address is named Tailscale, any other direct dial Direct")
    func directOverTailnet() {
        #expect(SessionPath(dialled: .direct, moved: .tailnet).chipTitle == "Tailscale")
        #expect(SessionPath(dialled: .direct).chipTitle == "DIRECT")
    }

    @Test("a change that left Wi-Fi alone keeps a direct or LAN session where it is, and knocks again for a relayed one", arguments: [
        (ConnectionPath.direct, PathKind?.none, true), (.direct, .tailnet, true), (.lan, nil, true), (.relay, .lan, true),
        (.relay, nil, false), (.relay, .ipv6, false), (.lan, .relay, false), (.direct, .relay, false),
    ])
    func unchangedWiFi(dialled: ConnectionPath, moved: PathKind?, stays: Bool) {
        let path = SessionPath(dialled: dialled, moved: moved)
        #expect(path.staysThroughNetworkChange(lanLeftAlone: true) == stays)
        #expect(!path.staysThroughNetworkChange(lanLeftAlone: false))
    }

    @Test("a session on the LAN says LAN however it was dialled", arguments: [ConnectionPath.lan, .relay, .direct])
    func onTheLANHoweverDialled(dialled: ConnectionPath) {
        #expect(SessionPath(dialled: dialled, moved: .lan).chipTitle == "LAN")
    }

    @Test("a session that never moved is where it was dialled, and has not used a direct path")
    func unmoved() {
        #expect(SessionPath(dialled: .lan).current == .lan)
        #expect(SessionPath(dialled: .relay).current == .relay)
        #expect(SessionPath(dialled: .lan).chipTitle == "LAN")
        #expect(!SessionPath(dialled: .relay).usedDirectPath)
    }

    @Test("falling back to the relay after a direct path is a relay session again")
    func fellBack() {
        let path = SessionPath(dialled: .relay, moved: .relay)
        #expect(path.current == .relay)
        #expect(!path.isOnLAN)
        #expect(!path.usedDirectPath)
    }

    @Test("every kind has a diagnostics name of its own, so a relayed session cannot be exported as a direct one")
    func diagnostics() {
        let names = PathKind.allCases.map { SessionPath(dialled: .relay, moved: $0).diagnosticsName }
        #expect(!names.contains(""))
        #expect(Set(names).count == PathKind.allCases.count)
        #expect(SessionPath(dialled: .relay).diagnosticsName == "relay")
        #expect(SessionPath(dialled: .relay, moved: .lan).diagnosticsName == "LAN")
    }
}

@Suite("Where a client's picture goes, as the Mac shows it")
struct HostPicturePathTests {
    @Test("a LAN client is on the LAN; a relayed one is wherever its direct path went, else the relay")
    func picture() {
        #expect(PathKind.picture(viaRelay: false, direct: nil) == .lan)
        #expect(PathKind.picture(viaRelay: true, direct: nil) == .relay)
        #expect(PathKind.picture(viaRelay: true, direct: .tailnet) == .tailnet)
        #expect(PathKind.picture(viaRelay: true, direct: .lan) == .lan)
    }

    @Test("the Live Activity says direct for every peer-to-peer kind, the only word shipped phones decode")
    func liveActivity() {
        #expect(LiveActivityPath(.lan) == .lan)
        #expect(LiveActivityPath(.relay) == .relay)
        for kind in [PathKind.ipv6, .forward, .punched, .tailnet] {
            #expect(LiveActivityPath(kind) == .direct)
        }
    }

    @Test("analytics name Tailscale on its own and fold the other direct kinds into direct")
    func route() {
        #expect(HostEventCodes.Route(.tailnet) == .tailnet)
        #expect(HostEventCodes.Route(.ipv6) == .direct)
        #expect(HostEventCodes.Route(.forward) == .direct)
        #expect(HostEventCodes.Route(.lan) == .lan)
        #expect(HostEventCodes.Route(.relay) == .relay)
    }
}
