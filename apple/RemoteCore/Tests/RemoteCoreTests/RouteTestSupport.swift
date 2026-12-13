import Foundation
import Network

@testable import RemoteCore

/// Shared shapes for the routing tests, named after what they stand for in the field.
enum RouteSamples {
    static let hostID = "route-mac"
    static let name = "Route Mac"
    /// The Mac's address on the iPhone hotspot, as seen in the device log of 13 December.
    static let hotspotAddress = "172.20.10.2:51515"
    /// The Mac's Tailscale address from the same log.
    static let tailnetAddress = "100.96.94.121:51515"
    static let malformedAddress = "not an address"

    static func lanHost(_ host: String, port: UInt16, id: String = hostID) -> DiscoveredHost {
        DiscoveredHost(
            id: id, name: name,
            endpoint: .hostPort(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port) ?? .any),
            protocolVersion: ProtocolInfo.version, interfaceCount: 1
        )
    }

    /// A Bonjour-name entry, the shape the app remembers for a LAN Mac.
    static let serviceHost = DiscoveredHost(
        id: hostID, name: name,
        endpoint: .service(name: name, type: "_peering._udp", domain: "local.", interface: nil),
        protocolVersion: ProtocolInfo.version, interfaceCount: 1
    )

    static let relay = ClientSession.Target.relay(hostID: hostID, name: name, entitlement: RelayEntitlement())

    static let timeouts = RouteDecision.Timeouts(current: 6, possiblyStale: 2)
}

/// A target written as the route it takes, so a test reads `"hotspot 172.20.10.2:51515"` rather than matching enums.
func routeDescription(_ target: ClientSession.Target?) -> String {
    switch target {
    case .discovered(let host):
        switch host.endpoint {
        case .hostPort(let address, let port): "lan \(address):\(port.rawValue)"
        case .service(let name, _, _, _): "lan service \(name)"
        default: "lan other"
        }
    case .tailnet(_, _, let host, let port): "tailnet \(host):\(port)"
    case .relay: "relay"
    case .relayPairing: "relay pairing"
    case .address(let host, let port): "address \(host):\(port)"
    case nil: "nothing"
    }
}
