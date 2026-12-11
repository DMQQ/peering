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

    /// Whether a Tailscale dial is on offer for this Mac right now, for the connection menu.
    func canConnectOverTailscale(hostID: String) -> Bool {
        tailnetTarget(hostID: hostID) != nil
    }

    /// Explicit route choice from the trusted-Mac row: Tailscale only, no relay behind it.
    func connectToTrustedOverTailscale(hostID: String) {
        guard let target = tailnetTarget(hostID: hostID) else { return }
        pendingHostID = nil
        connect(to: target, replacing: nil, allowsTailnet: false)
    }

    /// A relay dial becomes a race: the Mac's Tailscale address first, free and not metered, with the relay as the rival. So a free plan with no relay time left still connects on a tailnet.
    func tailnetRace(for target: ClientSession.Target) -> (ClientSession.Target, relay: ClientSession.Target)? {
        guard case .relay(let hostID, _, _) = target, let tailnet = tailnetTarget(hostID: hostID) else { return nil }
        return (tailnet, target)
    }
}
