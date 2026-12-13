import Foundation
import RemoteCore

extension SessionModel {
    /// A pinned dial to the Mac's Tailscale address, when this phone has Tailscale up and the Mac announced one before.
    func tailnetTarget(hostID: String) -> ClientSession.Target? {
        guard pins.hostIDs.contains(hostID), HostCandidates.thisDeviceOnTailnet(),
              let entry = RememberedTailnetAddresses.addresses(for: hostID).first,
              let parsed = DirectCandidates.parse(entry) else { return nil }
        let name = displayName(forHostID: hostID) ?? String(localized: "A Mac")
        return .tailnet(hostID: hostID, name: name, host: parsed.host, port: parsed.port)
    }
}
