import Foundation
import RemoteCore

extension HostModel {
    /// Where a client's picture goes now: a session that came through the relay and moved onto this network is on the LAN, as the phone shows it.
    func path(of client: ConnectedClient) -> ClientSession.DatagramPath {
        guard client.viaRelay else { return .lan }
        guard directPathOpen else { return .relay }
        if directPathOnTailnet { return .tailnet }
        return directPathOnLAN ? .lan : .direct
    }

    static func badge(for path: ClientSession.DatagramPath) -> String {
        switch path {
        case .lan: "LAN"
        case .direct: "P2P"
        case .relay: "RELAY"
        // A product name, the same in every language.
        case .tailnet: "Tailscale"
        }
    }
}
