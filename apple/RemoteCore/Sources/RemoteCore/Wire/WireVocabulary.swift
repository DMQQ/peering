import Foundation

/// The messages whose receiving session ends when one cannot be decoded: what a phone sends the Mac. They are read here first, as they come off the link, so one with a case or value this build has no name for is skipped before that session sees it.
/// What the Mac sends needs none of this: the client session reads each of those once, with ``MessageCodec/decodeIfKnown(_:from:unknown:)``.
enum WireVocabulary {
    static func unknownValue(in frame: Frame) -> UnknownWireValue? {
        switch frame.kind {
        case .command: unknownValue(RemoteCommand.self, in: frame)
        case .terminalRequest: unknownValue(TerminalRequest.self, in: frame)
        case .agentRequest: unknownValue(AgentRequest.self, in: frame)
        case .previewRequest: unknownValue(PreviewProxyCommand.self, in: frame, limit: PreviewProxyLimits.maxRequestFrameBytes)
        case .videoTransport: unknownValue(VideoTransportRequest.self, in: frame)
        case .activityToken: unknownValue(ActivityTokenPayload.self, in: frame)
        default: nil
        }
    }

    /// `frames` without the ones to skip, which are added to `skipped`.
    static func understood(_ frames: [Frame], skipped: inout [WireSkip]) -> [Frame] {
        frames.filter { frame in
            guard let unknown = unknownValue(in: frame) else { return true }
            skipped.append(.value(unknown, in: frame.kind))
            return false
        }
    }

    private static func unknownValue<Message: Decodable>(
        _ type: Message.Type, in frame: Frame, limit: Int = ProtocolInfo.maxControlPayload
    ) -> UnknownWireValue? {
        // Its session refuses a payload over the limit unread; reading it here first would undo that.
        guard ControlPayloadSize.fits(frame.payload, limit: limit) else { return nil }
        var unknown: UnknownWireValue?
        // A payload that is malformed is handed on: its session ends on it, as it always has.
        _ = try? MessageCodec.decodeIfKnown(type, from: frame.payload) { unknown = $0 }
        return unknown
    }
}
