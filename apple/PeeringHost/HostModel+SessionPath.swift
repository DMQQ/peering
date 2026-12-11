import Foundation
import RemoteCore

extension HostModel {
    /// Where a client's picture goes now: a session that came through the relay and moved onto this network is on the LAN, as the phone shows it.
    func path(of client: ConnectedClient) -> PathKind {
        .picture(viaRelay: client.viaRelay, direct: directPathKind)
    }
}
