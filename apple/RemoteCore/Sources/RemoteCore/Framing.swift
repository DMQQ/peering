import Foundation

/// The first frame on a connection is always ``connectionRole``; see ``ConnectionRole``.
public enum MessageKind: UInt8, Sendable, CaseIterable {
    case connectionRole = 0x01

    case clientHello = 0x02
    case serverHello = 0x03

    case pairConfirm = 0x04
    case pairResult = 0x05
    /// Hash commitment to an ephemeral public key, sent *before* any reveal: the order is the security
    /// property, since without it an attacker can grind a keypair until it produces the digits the
    /// host is about to display. See ``PairingSAS``.
    case pairCommit = 0x0E
    case pairReveal = 0x0F

    case command = 0x06
    case catalog = 0x07
    case setCaptureSource = 0x08
    case ping = 0x0B
    case pong = 0x0C
    case error = 0x0D

    case videoConfig = 0x09
    case videoFrame = 0x0A

    /// A standing host condition the client should say out loud, not an ``error`` (which ends the session). A sleeping display is the case: healthy frames, all black. `nil` clears.
    case notice = 0x10

    case clipboardContent = 0x11

    case audioConfig = 0x13

    case audioFrame = 0x14

    case terminalRequest = 0x15

    case terminalEvent = 0x16

    /// Fallback for a network that blocks the video transport: the ``videoFrame`` bytes cut to fit a control message.
    case videoChunk = 0x17

    /// Client asks the host to move video between transport and control channel. The host cannot tell a datagram lost at the first router, so the end that sees nothing arriving speaks.
    case videoTransport = 0x18

    /// Carries nothing; a client asks only on a relayed session.
    case videoKeyRequest = 0x19

    /// Travels inside the control channel's TLS session, so the relay only forwards ciphertext.
    case videoKey = 0x1A
    /// Opening it proves the datagram came from the peer and not from someone spoofing a source address, which the relay's introduction cannot vouch for.
    case directProbe = 0x1B
    /// The Mac's keyboard focus moved. JSON-encoded ``TextFocus``.
    case textFocus = 0x1C
    /// What the focused text field holds and where its caret is. JSON-encoded ``FieldState``.
    case fieldState = 0x1D

    /// An authenticated client's agent chat request. JSON-encoded ``AgentRequest``.
    case agentRequest = 0x1E

    /// Agent session listings, stream events and replays from the host. JSON-encoded ``AgentEvent``.
    case agentEvent = 0x1F

    /// The phone's web preview asking the Mac to fetch from its own loopback. JSON-encoded ``PreviewProxyCommand``.
    case previewRequest = 0x20

    /// The answer, in pieces. JSON-encoded ``PreviewProxyEvent``.
    case previewEvent = 0x21

    /// Where the Mac's pointer is after something other than this client moved it. JSON-encoded ``NormalizedPoint``.
    case pointerReport = 0x22

    /// The client app left or returned to the foreground. JSON-encoded ``ClientStatePayload``.
    case clientState = 0x23

    /// The Live Activity push tokens the phone holds. JSON-encoded ``ActivityTokenPayload``.
    case activityToken = 0x24

    /// Pointer movement on the datagram path straight to the Mac. JSON-encoded ``DirectCommand``. Only sent to a host that set ``ServerHello/supportsDirectInput``.
    case directCommand = 0x25

    /// Addresses at which the sender can be reached directly, sealed on the datagram lane. JSON-encoded ``DirectCandidates``. Only sent to a client that set ``ClientHello/supportsDirectCandidates``.
    case directCandidates = 0x26

    /// A frame of the control connection's byte stream, or an acknowledgement of one, sealed on the datagram lane. Raw ``ControlPipeFrame`` bytes. Sent only while the direct path is live; the relay's TCP connection carries the same frames otherwise.
    case controlPipe = 0x27

    /// A frame of one independent stream, or an acknowledgement of one: a stream id byte, then a ``ControlPipeFrame``. Carried sealed on the datagram lane while it is live, and inside the control connection otherwise. Sent only when both ends said ``ClientHello/supportsStreams`` and ``ServerHello/supportsStreams``.
    case stream = 0x28

    /// Carries nothing. The phone's Disconnect, sent so the Mac ends the session at once instead of waiting out its silence limit when the transport's own close goes missing.
    case goodbye = 0x29

    /// The Mac's frontmost application changed. JSON-encoded ``FrontmostApp``. Sent only to a client that set ``ClientHello/supportsFrontmostApp``.
    case frontmostApp = 0x2A

    /// A ping on the datagram path, not a stream: its answer proves the route both ways whatever a stream is waiting on. Payload as ``ping``. Only sent to a host that set ``ServerHello/answersPathPings``.
    case pathPing = 0x2B

    /// The answer to ``pathPing``, carrying its payload back, also as a datagram.
    case pathPong = 0x2C

    /// The Mac's desktop wallpaper, small, as raw JPEG bytes. Sent once a session is authorized, only to a client that set ``ClientHello/readsWallpaper``.
    case wallpaper = 0x2D

    /// A file someone on the Mac sent to the phone. JSON-encoded ``FileOffer``. Sent only to a client that set ``ClientHello/acceptsFileOffers``.
    case fileOffer = 0x2E

    /// The host's settings as they stand now. JSON-encoded ``HostSettings``. Sent only to a client that set ``ClientHello/readsHostSettings``.
    case hostSettings = 0x2F

    /// Carries nothing. The person pressed Forget on the phone, so the Mac unpairs it too. Sent only to a host that set ``ServerHello/unpairsOnRequest``.
    case unpair = 0x30
}

public enum FramingError: Error, LocalizedError, Equatable, Sendable {
    /// Thrown before buffering the payload, so a hostile length cannot exhaust memory.
    case frameTooLarge(declared: UInt32)
    case zeroLengthFrame
    /// The kind byte was not a known ``MessageKind``. Thrown only by ``FrameDecoder/next()``, which reads bytes this end framed itself; what a peer sends is read with ``FrameDecoder/nextKnown(skipped:)``.
    case unknownKind(UInt8)

    public var errorDescription: String? {
        switch self {
        case .frameTooLarge(let declared):
            return "The Mac sent a message this app cannot read (\(declared) bytes). The two ends may be running different versions."
        case .zeroLengthFrame:
            return "The Mac sent a malformed message. The two ends may be running different versions."
        case .unknownKind:
            return "The Mac sent a message this app does not recognise. Update whichever end is older."
        }
    }
}

public struct Frame: Equatable, Sendable {
    public let kind: MessageKind
    public let payload: Data

    public init(kind: MessageKind, payload: Data = Data()) {
        self.kind = kind
        self.payload = payload
    }
}

/// ```
/// ┌──────────────┬─────────┬─────────────────────┐
/// │ u32 length   │ u8 kind │ payload (length-1)  │
/// │ big-endian   │         │                     │
/// └──────────────┴─────────┴─────────────────────┘
/// ```
/// `length` counts the kind byte plus the payload. Feed it whatever bytes the transport hands over:
/// TCP delivers an arbitrary byte window, so frames arrive split, coalesced, or several at a time.
public struct FrameDecoder {
    /// Enforced on the declared length before buffering.
    public static let maxFrameLength: UInt32 = 16 * 1024 * 1024

    /// Control frames before a peer has proved who it is are hellos and pairing steps, a few hundred bytes each.
    public static let unprovenPeerFrameLimit: UInt32 = 64 * 1024

    private var buffer: [UInt8] = []
    private var readIndex = 0

    /// The largest frame this decoder will buffer; lowered for a peer that has not authenticated.
    public var frameLimit: UInt32 = FrameDecoder.maxFrameLength

    public init() {}

    public var bufferedByteCount: Int { buffer.count - readIndex }

    public mutating func append<D: DataProtocol>(_ data: D) {
        buffer.append(contentsOf: data)
    }

    public mutating func next() throws -> Frame? {
        guard let whole = try wholeFrame() else { return nil }
        guard let kind = MessageKind(rawValue: whole.rawKind) else {
            throw FramingError.unknownKind(whole.rawKind)
        }
        return take(whole.total, as: kind)
    }

    /// As ``next()``, for what a peer sent: a frame of a kind this build has no name for is stepped over, its kind byte added to `skipped`, so a newer peer's message costs nothing but itself. The length limits hold for it too.
    public mutating func nextKnown(skipped: inout [UInt8]) throws -> Frame? {
        while let whole = try wholeFrame() {
            if let kind = MessageKind(rawValue: whole.rawKind) { return take(whole.total, as: kind) }
            skipped.append(whole.rawKind)
            readIndex += whole.total
            compactIfWorthwhile()
        }
        return nil
    }

    /// Every whole frame now buffered, in order, read as ``nextKnown(skipped:)`` reads each.
    public mutating func drainKnown(skipped: inout [UInt8]) throws -> [Frame] {
        var frames: [Frame] = []
        while let frame = try nextKnown(skipped: &skipped) { frames.append(frame) }
        return frames
    }

    /// The kind byte and the length, header included, of the frame at the front, once all of it has arrived.
    private mutating func wholeFrame() throws -> (rawKind: UInt8, total: Int)? {
        guard bufferedByteCount >= 4 else {
            compactIfWorthwhile()
            return nil
        }

        let length = UInt32(buffer[readIndex]) << 24
            | UInt32(buffer[readIndex + 1]) << 16
            | UInt32(buffer[readIndex + 2]) << 8
            | UInt32(buffer[readIndex + 3])

        guard length >= 1 else { throw FramingError.zeroLengthFrame }
        guard length <= frameLimit else {
            throw FramingError.frameTooLarge(declared: length)
        }

        let total = 4 + Int(length)
        guard bufferedByteCount >= total else {
            compactIfWorthwhile()
            return nil
        }
        return (buffer[readIndex + 4], total)
    }

    private mutating func take(_ total: Int, as kind: MessageKind) -> Frame {
        let payload = Data(buffer[(readIndex + 5)..<(readIndex + total)])
        readIndex += total
        compactIfWorthwhile()
        return Frame(kind: kind, payload: payload)
    }

    private mutating func compactIfWorthwhile() {
        guard readIndex > 0 else { return }
        if readIndex == buffer.count {
            buffer.removeAll(keepingCapacity: true)
            readIndex = 0
        } else if readIndex >= 64 * 1024 && readIndex * 2 >= buffer.count {
            buffer.removeFirst(readIndex)
            readIndex = 0
        }
    }
}

public enum FrameEncoder {
    public static func encode(_ frame: Frame) -> Data {
        encode(kind: frame.kind, payload: frame.payload)
    }

    public static func encode(kind: MessageKind, payload: Data = Data()) -> Data {
        let length = UInt32(payload.count + 1) // kind byte + payload
        var out = Data(capacity: 4 + Int(length))
        out.append(UInt8(truncatingIfNeeded: length >> 24))
        out.append(UInt8(truncatingIfNeeded: length >> 16))
        out.append(UInt8(truncatingIfNeeded: length >> 8))
        out.append(UInt8(truncatingIfNeeded: length))
        out.append(kind.rawValue)
        out.append(payload)
        return out
    }
}

/// Which stream a connection carries. Control and video ride separate TCP connections so a 200 KB
/// keyframe cannot sit in front of the next mouse move: control latency is what the user feels.
public enum ConnectionRole: UInt8, Codable, Sendable {
    case control = 1
    case video = 2
}
