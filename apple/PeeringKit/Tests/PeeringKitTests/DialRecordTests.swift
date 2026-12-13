import Foundation
import Network
import Testing

@testable import PeeringKit
import RemoteCore

/// One sample of every kind of target. The switch in ``kindName(_:)`` has no default, so a new kind of target stops
/// these tests compiling until it is given a sample and an expected record here.
enum TargetSamples {
    static func lanHost(id: String) -> DiscoveredHost {
        DiscoveredHost(
            id: id, name: "Studio",
            endpoint: .hostPort(host: "192.168.1.20", port: 51515),
            protocolVersion: ProtocolInfo.version, interfaceCount: 1
        )
    }

    static let all: [ClientSession.Target] = [
        .discovered(lanHost(id: "mac-lan")),
        .relay(hostID: "mac-relay", name: "Studio", entitlement: RelayEntitlement()),
        .relayPairing(hostID: "typed-id", name: "A Mac", entitlement: RelayEntitlement()),
        .tailnet(hostID: "mac-tailnet", name: "Studio", host: "100.96.94.121", port: 51515),
        .address(host: "100.96.94.121", port: 51515),
        .address(host: "192.168.1.20", port: 51515),
    ]

    static func kindName(_ target: ClientSession.Target) -> String {
        switch target {
        case .discovered: "discovered"
        case .relay: "relay"
        case .relayPairing: "relayPairing"
        case .tailnet: "tailnet"
        case .address(let host, _): AddressScope.isInTailnetRange(host) ? "tailnet address" : "address"
        }
    }
}

@Suite("Dial record: what a dial writes down, per kind of target")
struct DialRecordTests {
    private struct Expected {
        let path: ConnectionPath
        let moved: PathKind?
        let pairing: String?
        let lastMac: DialRecord.LastMacID
        let remembersLANHost: Bool
    }

    private static let expected: [String: Expected] = [
        "discovered": Expected(path: .lan, moved: nil, pairing: nil, lastMac: .remember("mac-lan"), remembersLANHost: true),
        "relay": Expected(path: .relay, moved: nil, pairing: nil, lastMac: .remember("mac-relay"), remembersLANHost: false),
        "relayPairing": Expected(path: .relay, moved: nil, pairing: "typed-id", lastMac: .forget, remembersLANHost: false),
        "tailnet": Expected(path: .direct, moved: .tailnet, pairing: nil, lastMac: .remember("mac-tailnet"), remembersLANHost: false),
        "tailnet address": Expected(path: .direct, moved: .tailnet, pairing: nil, lastMac: .forget, remembersLANHost: false),
        "address": Expected(path: .direct, moved: nil, pairing: nil, lastMac: .forget, remembersLANHost: false),
    ]

    @Test("every kind of target has an expected record", arguments: TargetSamples.all)
    func everyKindIsCovered(_ target: ClientSession.Target) {
        #expect(Self.expected[TargetSamples.kindName(target)] != nil, "no expectation for \(TargetSamples.kindName(target))")
    }

    @Test("each field of the record is what that kind of target needs", arguments: TargetSamples.all)
    func recordMatches(_ target: ClientSession.Target) throws {
        let kind = TargetSamples.kindName(target)
        let want = try #require(Self.expected[kind])
        let record = DialRecord(for: target)
        #expect(record.connectionPath == want.path, "\(kind) path")
        #expect(record.movedPath == want.moved, "\(kind) moved path")
        #expect(record.pairingHostID == want.pairing, "\(kind) pairing")
        #expect(record.lastMacID == want.lastMac, "\(kind) last Mac")
        #expect((record.lanHostToRemember != nil) == want.remembersLANHost, "\(kind) LAN host")
    }

    @Test("a remembered last Mac is always the target's own Mac", arguments: TargetSamples.all)
    func lastMacIsTheTargetsMac(_ target: ClientSession.Target) {
        if case .remember(let id) = DialRecord(for: target).lastMacID {
            #expect(id == target.hostID)
        }
    }

    @Test("only a first pairing names a pairing Mac, and it never becomes the last Mac", arguments: TargetSamples.all)
    func pairingIsNeverRemembered(_ target: ClientSession.Target) {
        let record = DialRecord(for: target)
        if record.pairingHostID != nil { #expect(record.lastMacID == .forget) }
        if case .relayPairing = target { #expect(record.pairingHostID != nil) } else { #expect(record.pairingHostID == nil) }
    }
}

@Suite("Route decision and dial record agree on the path")
struct RouteDecisionDialRecordTests {
    private static let relay = ClientSession.Target.relay(hostID: "mac", name: "Mac", entitlement: RelayEntitlement())
    private static let timeouts = RouteDecision.Timeouts(current: 6, possiblyStale: 2)

    private static var addresses: [RouteAddresses] {
        var all: [RouteAddresses] = []
        for local in [false, true] {
            for bonjour in [false, true] {
                for hotspot in [false, true] {
                    for tailnet in [false, true] {
                        for relay in [false, true] {
                            all.append(RouteAddresses(
                                hostID: "mac", name: "Mac", phoneOnLocalNetwork: local,
                                bonjourHost: bonjour ? TargetSamples.lanHost(id: "mac") : nil,
                                hotspotAddress: hotspot ? "172.20.10.2:51515" : nil,
                                tailnetAddress: tailnet ? "100.96.94.121:51515" : nil,
                                relay: relay ? Self.relay : nil
                            ))
                        }
                    }
                }
            }
        }
        return all
    }

    @Test("a LAN plan is recorded as LAN, Tailscale as a direct path moved to Tailscale, relay as relay", arguments: addresses)
    func pathsAgree(_ addresses: RouteAddresses) {
        for intent in RouteIntent.allCases {
            let decision = addresses.decide(intent, timeouts: Self.timeouts)
            guard let dial = decision.dial else { continue }
            let record = DialRecord(for: dial.target)
            switch decision.plan {
            case .lan: #expect(record.connectionPath == .lan)
            case .tailnet: #expect(record.connectionPath == .direct && record.movedPath == .tailnet)
            case .relay: #expect(record.connectionPath == .relay)
            case .wait, .unavailable: Issue.record("\(decision.plan) dialled \(dial.target)")
            }
            #expect(record.lastMacID == .remember("mac"), "a planned route always names its Mac")
        }
    }
}
