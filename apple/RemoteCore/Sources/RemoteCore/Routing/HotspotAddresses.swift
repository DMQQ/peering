import Foundation

/// The address a Mac has on this iPhone's Personal Hotspot, kept so a reconnect can dial it straight. With the phone
/// sharing its connection, iOS reports the phone as on cellular, and the LAN rule skipped the hotspot entirely: every
/// relaunch went to Tailscale over cellular (600 ms and more) while the Mac was a few metres away on 172.20.10.2.
public enum HotspotAddresses {
    /// The subnet iOS gives hotspot clients: 172.20.10.0/28, the phone itself at .1.
    public static func isHotspotClient(_ host: String) -> Bool {
        let bare = host.lowercased().hasPrefix("::ffff:") ? String(host.dropFirst(7)) : host
        let parts = bare.split(separator: ".")
        guard parts.count == 4, parts[0] == "172", parts[1] == "20", parts[2] == "10", let last = Int(parts[3]) else { return false }
        return (2...14).contains(last)
    }

    /// The hotspot entry of `announced` (`host:port` each), if the Mac has one.
    public static func pick(from announced: [String]) -> String? {
        announced.first { entry in DirectCandidates.parse(entry).map { isHotspotClient($0.host) } ?? false }
    }
}
