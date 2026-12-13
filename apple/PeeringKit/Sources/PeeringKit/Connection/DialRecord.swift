import RemoteCore

/// Everything a dial writes down about itself, decided from the target alone. The app applies all of it in one place,
/// so a new kind of target cannot be added with one of these forgotten: the initialiser's switch will not compile.
public struct DialRecord: Equatable, Sendable {
    /// What happens to the remembered "last Mac" a relaunch resumes.
    public enum LastMacID: Equatable, Sendable {
        case remember(String)
        /// Nothing proven about which Mac this is yet; the handshake records the real ID.
        case forget
    }

    public let connectionPath: ConnectionPath
    /// The route the chip names when it is more exact than the path (a Tailscale address is a direct path).
    public let movedPath: PathKind?
    /// Set only while pairing with a Mac by its ID over the relay.
    public let pairingHostID: String?
    public let lastMacID: LastMacID
    /// A Bonjour or address entry that reached the Mac, kept so the next launch can race it against the relay.
    public let lanHostToRemember: DiscoveredHost?

    public init(for target: ClientSession.Target) {
        switch target {
        case .discovered(let host):
            self.init(.lan, lastMacID: .remember(host.id), lanHostToRemember: host)
        case .relay(let hostID, _, _):
            self.init(.relay, lastMacID: .remember(hostID))
        case .relayPairing(let hostID, _, _):
            // A half-typed ID remembered as the last Mac would be dialled again by the reconnect ladder.
            self.init(.relay, pairingHostID: hostID, lastMacID: .forget)
        case .tailnet(let hostID, _, _, _):
            self.init(.direct, movedPath: .tailnet, lastMacID: .remember(hostID))
        case .address(let host, _):
            // A different Mac's ID left over from before could make a retry dial the relay for the wrong machine.
            self.init(.direct, movedPath: AddressScope.isInTailnetRange(host) ? .tailnet : nil, lastMacID: .forget)
        }
    }

    private init(
        _ connectionPath: ConnectionPath, movedPath: PathKind? = nil, pairingHostID: String? = nil,
        lastMacID: LastMacID, lanHostToRemember: DiscoveredHost? = nil
    ) {
        self.connectionPath = connectionPath
        self.movedPath = movedPath
        self.pairingHostID = pairingHostID
        self.lastMacID = lastMacID
        self.lanHostToRemember = lanHostToRemember
    }
}
