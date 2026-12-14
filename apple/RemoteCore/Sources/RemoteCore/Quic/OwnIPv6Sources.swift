import Darwin
import Foundation

/// The global IPv6 addresses the Mac knocks from, refreshed by the listener's housekeeping tick.
struct OwnIPv6Sources {
    /// The sending-address lookup opens a socket and connects it; the interface list is cheap, so it is read every tick and the lookup only when the list changed or this long has passed.
    static let lookupInterval: Duration = .seconds(30)

    private(set) var addresses: [in6_addr] = []
    private var interfaces: [HostCandidates.InterfaceAddress] = []
    private var sending: String?
    private var lastLookup: ContinuousClock.Instant?

    mutating func refresh(
        now: ContinuousClock.Instant = .now,
        interfaces current: [HostCandidates.InterfaceAddress] = HostCandidates.interfaceAddresses(),
        sendingAddress: () -> String? = HostCandidates.ipv6SendingAddress
    ) {
        if lastLookup.map({ now - $0 >= Self.lookupInterval }) ?? true || current != interfaces {
            sending = sendingAddress()
            lastLookup = now
        }
        interfaces = current
        addresses = HostCandidates.knockSources(from: current, sendingFrom: sending)
    }
}
