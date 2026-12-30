import Foundation

/// Does not carry the host's public key: the client takes it from the TLS certificate it received, so a man-in-the-middle cannot make both screens agree.
public struct ServerHello: Codable, Sendable, Equatable {
    public var serverID: String
    public var hostName: String
    public var protocolVersion: UInt16
    public var alreadyPaired: Bool
    /// Physical interface MACs for Wake-on-LAN, colon-separated hex.
    public var macAddresses: [String]?

    /// Not a version fact: the host sends `VirtualDisplay.isAvailable`, since an OS without the private API has nothing to offer. `nil` reads as no.
    public var supportsVirtualDisplayManagement: Bool?

    /// A phone uses this to suppress its duplicate local banner. `nil` reads as false.
    public var pushesTerminalAlertsWhileConnected: Bool?

    /// Which agents this host chats with. `nil` reads as Claude Code and Codex only.
    public var agentChatAgents: [String]?

    /// Which platform this host runs on (`"macos"`, `"windows"`). A client may use it to choose key codes and to hide what only a Mac does.
    public var hostPlatform: String?

    /// Whether this host reads pointer movement from a direct datagram. `nil` reads as no.
    public var supportsDirectInput: Bool?

    /// Whether this host answers a client that asked for streams with streams. `nil` reads as no: a host that has not heard of them sends plain frames.
    public var supportsStreams: Bool?

    /// Whether this host answers a ``Frame/Kind/pathPing`` on a QUIC session. `nil` reads as no: an older host cannot read the kind.
    public var answersPathPings: Bool?

    /// Whether this host reads the phone's own ``Frame/Kind/directCandidates`` on a QUIC session and knocks toward them. `nil` reads as no: an older host ends the session on a kind it does not expect.
    public var acceptsClientCandidates: Bool?

    /// Whether this host reads ``RemoteCommand/quitApplication(bundleIdentifier:)``. `nil` reads as no: an older host cannot decode it.
    public var quitsApplications: Bool?

    /// Whether this host reads ``RemoteCommand/raiseApplication(bundleIdentifier:windowID:)``. `nil` reads as no.
    public var raisesApplications: Bool?
    /// Whether this host answers ``TerminalRequest/searchFiles(sessionID:query:)``.
    public var searchesFiles: Bool?

    /// Whether this host reads ``RemoteCommand/setHostSettings(_:)``. `nil` reads as no: an older host cannot decode it.
    public var acceptsHostSettings: Bool?

    /// The host app's `CFBundleShortVersionString`, so a report from the field says which build was on the other end. `nil` is a host from before this field, or one that has no version to give.
    public var hostAppVersion: String?

    /// The host app's `CFBundleVersion`. `nil` as ``hostAppVersion``.
    public var hostAppBuild: String?

    /// The host's operating system version (`"15.2.1"`). `nil` as ``hostAppVersion``.
    public var hostSystemVersion: String?

    /// Whether this host steps over a frame kind, a message case or an enum value it has no name for and keeps the session, on every path a phone reaches it by. `nil` reads as no: a build from before this field ends the session on one.
    /// What it allows a sender is said on ``ClientSession/peerSkipsUnknownMessages``.
    public var skipsUnknownMessages: Bool?

    /// Whether this host unpairs a phone that sends ``MessageKind/unpair``. `nil` reads as no: an older host does not know the kind.
    public var unpairsOnRequest: Bool?

    /// The computer's product name (`"MacBook Pro (14-inch, 2023)"`), or its model identifier where it has none. A phone draws the host as it. `nil` as ``hostAppVersion``.
    public var hostModel: String?

    public init(
        serverID: String,
        hostName: String,
        protocolVersion: UInt16,
        alreadyPaired: Bool,
        macAddresses: [String]? = nil,
        supportsVirtualDisplayManagement: Bool? = nil,
        pushesTerminalAlertsWhileConnected: Bool? = nil,
        agentChatAgents: [String]? = nil,
        hostPlatform: String? = nil,
        supportsDirectInput: Bool? = nil,
        supportsStreams: Bool? = nil,
        answersPathPings: Bool? = nil,
        acceptsClientCandidates: Bool? = nil,
        quitsApplications: Bool? = nil,
        raisesApplications: Bool? = nil,
        searchesFiles: Bool? = nil,
        acceptsHostSettings: Bool? = nil,
        hostAppVersion: String? = nil,
        hostAppBuild: String? = nil,
        hostSystemVersion: String? = nil,
        skipsUnknownMessages: Bool? = nil,
        unpairsOnRequest: Bool? = nil,
        hostModel: String? = nil
    ) {
        self.serverID = serverID
        self.hostName = hostName
        self.protocolVersion = protocolVersion
        self.alreadyPaired = alreadyPaired
        self.macAddresses = macAddresses
        self.supportsVirtualDisplayManagement = supportsVirtualDisplayManagement
        self.pushesTerminalAlertsWhileConnected = pushesTerminalAlertsWhileConnected
        self.agentChatAgents = agentChatAgents
        self.hostPlatform = hostPlatform
        self.supportsDirectInput = supportsDirectInput
        self.supportsStreams = supportsStreams
        self.answersPathPings = answersPathPings
        self.acceptsClientCandidates = acceptsClientCandidates
        self.quitsApplications = quitsApplications
        self.raisesApplications = raisesApplications
        self.searchesFiles = searchesFiles
        self.acceptsHostSettings = acceptsHostSettings
        self.hostAppVersion = hostAppVersion
        self.hostAppBuild = hostAppBuild
        self.hostSystemVersion = hostSystemVersion
        self.skipsUnknownMessages = skipsUnknownMessages
        self.unpairsOnRequest = unpairsOnRequest
        self.hostModel = hostModel
    }
}
