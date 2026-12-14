import Foundation

/// The QUIC streams a session carries, one per kind of traffic so a loss or a large transfer in one never delays another. Each direction opens its own unidirectional streams, so neither end waits for the other to open one.
public enum QuicStreamClass: Int, CaseIterable, Sendable {
    case control
    case pulse
    case terminal
    case agent
    case files

    /// RFC 9218 urgency: lower goes first. Pings and pongs ahead of control: a pong is a few bytes, and one queued behind a catalogue picture made the phone end a live session.
    var urgency: UInt8 {
        switch self {
        case .pulse: 0
        case .control: 1
        case .terminal: 3
        case .agent: 4
        case .files: 6
        }
    }

    /// A transfer shares its turn with others of its urgency instead of finishing first.
    var isIncremental: Bool { self == .files }

    /// Client-initiated unidirectional ids are 2, 6, 10…; server-initiated 3, 7, 11….
    func streamID(sentByClient: Bool) -> UInt64 {
        UInt64(rawValue) * 4 + (sentByClient ? 2 : 3)
    }

    init?(streamID: UInt64) {
        guard streamID % 4 >= 2 else { return nil }
        self.init(rawValue: Int(streamID / 4))
    }

    /// Where a frame goes: a stream, or nil for the kinds that travel as datagrams (picture, sound, direct pointer input, path pings), which are never retransmitted.
    static func of(_ frame: Frame) -> QuicStreamClass? {
        switch frame.kind {
        case .videoFrame, .audioFrame, .directCommand, .pathPing, .pathPong:
            return nil
        // A clipboard arrives here already in pieces. As datagrams each piece was split again, and the receiver refuses a chunk of a chunk, so any clipboard over one piece (16 KB) was lost.
        case .videoChunk:
            switch VideoChunk.innerKind(of: frame) {
            case .command, .clipboardContent: return .control
            default: return nil
            }
        // The stream descriptions too: on the control stream they queued behind the capture catalogue, which a fresh LTE path takes seconds to carry, and the picture waited on them (5 s at every connect over a tailnet). Every build decodes frames from any stream, so this needs no guard.
        case .ping, .pong, .videoConfig, .audioConfig:
            return .pulse
        case .terminalRequest, .terminalEvent:
            return StreamRouting.isFileWork(frame.payload) ? .files : .terminal
        case .agentRequest, .agentEvent, .previewRequest, .previewEvent:
            return .agent
        default:
            return .control
        }
    }
}
