import Foundation

/// A twelve-byte question and its answer, sent beside the QUIC traffic on the same sockets, to find out whether an address reaches the Mac before quiche is asked to validate a path to it.
///
/// Trap: asking quiche to probe an address that never answers, repeatedly, left the live path unable to send for ~15 s at a time (quiche serves a path waiting to probe ahead of the one carrying data). An address that has answered this is worth a real probe; one that has not never touches the connection.
///
/// The first byte is zero, so QUIC's fixed bit is clear: no QUIC stack reads these, and a Mac from before this existed drops them like the one-byte knock.
enum DirectProbe {
    private static let requestTag: [UInt8] = [0x00, 0x50, 0x51, 0x01]
    private static let replyTag: [UInt8] = [0x00, 0x50, 0x51, 0x02]
    private static let length = 12

    static func request() -> Data {
        var bytes = requestTag
        for _ in 0..<(length - requestTag.count) { bytes.append(UInt8.random(in: 0...255)) }
        return Data(bytes)
    }

    /// The answer to `packet`, or nil when it is not one of these questions.
    static func reply(to packet: Data) -> Data? {
        guard packet.count == length, packet.starts(with: requestTag) else { return nil }
        return Data(replyTag) + packet.dropFirst(requestTag.count)
    }

    static func isReply(_ packet: Data) -> Bool {
        packet.count == length && packet.starts(with: replyTag)
    }

    /// Whether `reply` answers `request`: the random tail comes back unchanged, so a reply-shaped packet nobody asked for proves nothing.
    static func reply(_ reply: Data, answers request: Data) -> Bool {
        isReply(reply) && reply.dropFirst(replyTag.count) == request.dropFirst(requestTag.count)
    }
}
