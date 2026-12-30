import Foundation

public struct ClientHello: Codable, Sendable, Equatable {
    public var clientID: String
    public var clientName: String
    public var protocolVersion: UInt16
    /// Advisory only: the host decides, since only it knows its pin store.
    public var wantsPairing: Bool

    /// Honoured only for a client the Mac already trusts.
    public var resumeSource: CaptureSource?

    /// Set only by a phone that dialled a Mac by its ID and holds no pin for it, so the Mac may still trust the phone's key while the phone has forgotten the Mac. Without it that pair was stuck: the Mac answered "already paired" and the phone refused to proceed. `nil` reads as no.
    public var lostPairing: Bool?

    /// Set when the person chose to displace the phone that is using this Mac. Honoured only for a client whose key the Mac has pinned.
    public var takesOver: Bool?

    /// Which platform this client runs on, for a host whose behaviour differs by it (`"android"`, `"ios"`). Optional and additive: `nil` is an iPhone build from before this field.
    public var clientPlatform: String?

    /// The codecs this client decodes, best first (`"hevc"`, `"h264"`). Optional and additive: `nil` is a client from before this field, which decodes both.
    public var videoCodecs: [String]?

    /// Whether this client probes addresses the host announces on the datagram lane. `nil` reads as no.
    public var supportsDirectCandidates: Bool?

    /// Whether this client sends the frame protocol over independent streams (see ``StreamID``). Said only on a relayed connection, where the datagram lane can carry them. `nil` reads as no.
    public var supportsStreams: Bool?

    /// A random tag for this connection attempt, kept across automatic resumes, so analytics on the phone and the Mac can be joined. Optional and additive: `nil` is a client from before this field, and a host that does not know it ignores the key.
    public var sessionRef: String?

    /// Whether this client reads ``MessageKind/frontmostApp``. `nil` reads as no: an older build fails on a kind it does not know.
    public var supportsFrontmostApp: Bool?

    /// Whether this client decodes ``AgentStreamEvent/Payload/thinking(text:)``. `nil` reads as no: an older build fails the whole agent message on a case it does not know.
    public var readsAgentThinking: Bool?

    /// Whether this client reads ``MessageKind/wallpaper``. `nil` reads as no: an older build fails on a kind it does not know.
    public var readsWallpaper: Bool?

    /// Whether this client reads ``MessageKind/fileOffer``. `nil` reads as no: an older build fails on a kind it does not know.
    public var acceptsFileOffers: Bool?

    /// Whether this client reads ``MessageKind/hostSettings``. `nil` reads as no: an older build fails on a kind it does not know.
    public var readsHostSettings: Bool?

    /// Whether this client steps over a frame kind, a message case or an enum value it has no name for and keeps the session. `nil` reads as no: a build from before this field ends the session on one.
    /// What it allows a sender is said on ``ClientSession/peerSkipsUnknownMessages``; the Mac's session holds the same fact about its phone.
    public var skipsUnknownMessages: Bool?

    /// Whether the Mac skips pairing for a client whose key it has pinned. The one place the rule lives, because the Mac cannot unit-test its handshake.
    public static func hostTreatsAsPaired(clientKeyIsPinned: Bool, lostPairing: Bool?) -> Bool {
        clientKeyIsPinned && lostPairing != true
    }

    public init(
        clientID: String,
        clientName: String,
        protocolVersion: UInt16,
        wantsPairing: Bool,
        resumeSource: CaptureSource? = nil,
        lostPairing: Bool? = nil,
        takesOver: Bool? = nil,
        clientPlatform: String? = nil,
        videoCodecs: [String]? = nil,
        sessionRef: String? = nil,
        supportsDirectCandidates: Bool? = nil,
        supportsStreams: Bool? = nil,
        supportsFrontmostApp: Bool? = nil,
        readsAgentThinking: Bool? = nil,
        readsWallpaper: Bool? = nil,
        acceptsFileOffers: Bool? = nil,
        readsHostSettings: Bool? = nil,
        skipsUnknownMessages: Bool? = nil
    ) {
        self.skipsUnknownMessages = skipsUnknownMessages
        self.readsHostSettings = readsHostSettings
        self.readsWallpaper = readsWallpaper
        self.acceptsFileOffers = acceptsFileOffers
        self.readsAgentThinking = readsAgentThinking
        self.supportsFrontmostApp = supportsFrontmostApp
        self.supportsDirectCandidates = supportsDirectCandidates
        self.supportsStreams = supportsStreams
        self.sessionRef = sessionRef
        self.lostPairing = lostPairing
        self.takesOver = takesOver
        self.clientPlatform = clientPlatform
        self.videoCodecs = videoCodecs
        self.clientID = clientID
        self.clientName = clientName
        self.protocolVersion = protocolVersion
        self.wantsPairing = wantsPairing
        self.resumeSource = resumeSource
    }
}

public struct PairingCommit: Codable, Sendable, Equatable {
    public var commitment: Data

    public init(commitment: Data) {
        self.commitment = commitment
    }
}

/// The value behind a ``PairingCommit``, checked against the earlier commitment before use, so a
/// peer that changed its mind after seeing the other side's contribution is caught here.
public struct PairingReveal: Codable, Sendable, Equatable {
    public var ephemeralPublicKey: Data
    public var nonce: Data

    public init(ephemeralPublicKey: Data, nonce: Data) {
        self.ephemeralPublicKey = ephemeralPublicKey
        self.nonce = nonce
    }
}

public struct PairConfirm: Codable, Sendable, Equatable {
    public var accepted: Bool
    /// ``PairingSAS/proof(secret:transcript:)``; absent when the digits were typed rather than scanned.
    public var proof: Data?

    public init(accepted: Bool, proof: Data? = nil) {
        self.accepted = accepted
        self.proof = proof
    }
}

public struct PairResult: Codable, Sendable, Equatable {
    public var accepted: Bool
    /// Present when `accepted` is false: a bare failure beside two screens looks like a bug.
    public var reason: String?

    public init(accepted: Bool, reason: String? = nil) {
        self.accepted = accepted
        self.reason = reason
    }
}

/// A standing condition on the host, or `nil` when there is none.
public struct NoticePayload: Codable, Sendable, Equatable {
    public let message: String?

    /// An SF Symbol picked by the host, which knows which thing is wrong (sleeping and disconnected screens both look black).
    public let symbol: String?

    /// Set while the Mac is locked: the display showing its lock screen. Present even when `message` is nil so a phone already on that display knows when the lock ends.
    public let lockedDisplayID: UInt32?

    /// A stable name for the condition, so a client can act on it without reading the sentence. Optional on the wire: a peer built before it neither sends nor needs it.
    public let code: String?

    /// Set with a system prompt the picture does not show: the display it is on. Optional on the wire, so a phone from before it ignores it.
    public let promptDisplayID: UInt32?

    /// Set with a system prompt the picture does not show: its words, as the Mac's dialog puts them, so the phone can say what the password approves. Optional on the wire.
    public let promptText: String?

    public init(
        message: String?, symbol: String? = nil, lockedDisplayID: UInt32? = nil, code: String? = nil,
        promptDisplayID: UInt32? = nil, promptText: String? = nil
    ) {
        self.message = message
        self.symbol = symbol
        self.lockedDisplayID = lockedDisplayID
        self.code = code
        self.promptDisplayID = promptDisplayID
        self.promptText = promptText
    }
}

public struct ClipboardPayload: Codable, Sendable, Equatable {
    /// A field rather than "whichever is set": both could be present and the ends would disagree on which wins.
    public enum Kind: String, Codable, Sendable, WireEnum {
        case text
        case image
    }

    public var kind: Kind
    public var text: String?
    /// PNG only: macOS puts a screenshot on the pasteboard as TIFF, which iOS cannot read.
    public var image: Data?
    /// Absent unless true, so an ordinary payload is byte for byte what older peers send.
    private var concealed: Bool?

    /// The app it was copied from marked it as secret, as password managers do: it may be pasted, never shown or kept.
    public var isConcealed: Bool { concealed ?? false }

    public init(kind: Kind, text: String? = nil, image: Data? = nil) {
        self.kind = kind
        self.text = text
        self.image = image
    }

    public func markedConcealed() -> ClipboardPayload {
        var payload = self
        payload.concealed = true
        return payload
    }

    public static func text(_ text: String) -> ClipboardPayload {
        ClipboardPayload(kind: .text, text: text)
    }

    public static func image(_ png: Data) -> ClipboardPayload {
        ClipboardPayload(kind: .image, image: png)
    }

    public var carriedImage: Data? {
        guard kind == .image, let image, image.count <= ClipboardLimits.maxImageBytes else { return nil }
        return image
    }

    /// An older Mac sends `{"text": ...}` with no `kind`, which the synthesised decoder would refuse; absent kind means text.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Read as `KnownCase` so a kind this build has no name for throws: as an optional enum it would read as nil, and nil here means text.
        kind = try container.decodeIfPresent(KnownCase<Kind>.self, forKey: .kind)?.value ?? .text
        text = try container.decodeIfPresent(String.self, forKey: .text)
        image = try container.decodeIfPresent(Data.self, forKey: .image)
        concealed = try container.decodeIfPresent(Bool.self, forKey: .concealed)
    }
}

/// A pong is matched to its ping by this number so a late one is discarded. It is a payload, not a new kind, so a Mac that ignores it answers with an empty pong.
public struct PingPayload: Codable, Sendable, Equatable {
    public let sequence: UInt64

    public init(sequence: UInt64) {
        self.sequence = sequence
    }
}

public struct ErrorPayload: Codable, Sendable, Equatable {
    public var code: String
    public var message: String

    public static let hostStoppedCode = HostErrorCode.hostStopped.rawValue
    public static let anotherDeviceCode = HostErrorCode.anotherDevice.rawValue

    public var hostCode: HostErrorCode { HostErrorCode(rawValue: code) }

    public init(code: String, message: String) {
        self.code = code
        self.message = message
    }
}

public enum MessageCodec {
    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        try JSONEncoder().encode(value)
    }

    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try JSONDecoder().decode(type, from: data)
    }
}
