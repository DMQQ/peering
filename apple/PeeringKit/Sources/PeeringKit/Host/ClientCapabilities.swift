import RemoteCore

/// What a phone's hello said it understands, which is what the Mac may send it. A build from before a field says nothing about it, and nothing is read as no: an older phone ends the session on a message it has no name for.
public struct ClientCapabilities: Sendable, Equatable {
    /// Probes addresses announced on the datagram lane. Read when it asks for that lane.
    public var supportsDirectCandidates = false
    public var supportsStreams = false
    public var supportsFrontmostApp = false
    public var readsAgentThinking = false
    public var readsWallpaper = false
    public var readsHostSettings = false
    public var acceptsFileOffers = false
    /// Steps over what it has no name for (``ClientHello/skipsUnknownMessages``).
    /// The rule for a sender: a new event or frame kind may go without a capability guard only to a phone with this set, and one the Mac needs acted on keeps its guard.
    public var skipsUnknownMessages = false
    /// What it said it decodes, or nil when it did not say.
    public var videoCodecs: [String]?

    /// A phone whose hello has not been read yet.
    public init() {}

    public init(_ hello: ClientHello) {
        supportsDirectCandidates = hello.supportsDirectCandidates == true
        supportsStreams = hello.supportsStreams == true
        supportsFrontmostApp = hello.supportsFrontmostApp == true
        readsAgentThinking = hello.readsAgentThinking == true
        readsWallpaper = hello.readsWallpaper == true
        readsHostSettings = hello.readsHostSettings == true
        acceptsFileOffers = hello.acceptsFileOffers == true
        skipsUnknownMessages = hello.skipsUnknownMessages == true
        videoCodecs = hello.videoCodecs
    }
}
