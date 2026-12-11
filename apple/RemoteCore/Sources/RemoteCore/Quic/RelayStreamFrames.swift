import Foundation

/// The relay's TCP carrier for QUIC packets, used where a network blocks UDP to the relay: the end
/// presents its relay token once, then each direction is a run of frames, a two byte big-endian
/// length and that many bytes. An empty frame from the end is a bare-token bind. See `stream_bridge`
/// in the relay.
public enum RelayStreamFrames {
    /// Sent after the token, in place of the UDP payload, to ask whether UDP reaches the relay.
    public static let ping = Data("PEERPING".utf8)
    public static let pong = Data("PEERPONG".utf8)

    public static func frame(_ packet: Data) -> Data {
        let length = UInt16(clamping: packet.count)
        var frame = Data([UInt8(length >> 8), UInt8(length & 0xFF)])
        frame.append(packet.prefix(Int(length)))
        return frame
    }

    /// Collects bytes as TCP delivers them and hands back each frame once it is whole.
    public struct Decoder: Sendable {
        private var pending = Data()

        public init() {}

        public mutating func append(_ bytes: Data) -> [Data] {
            pending.append(bytes)
            var frames: [Data] = []
            while pending.count >= 2 {
                let start = pending.startIndex
                let length = Int(pending[start]) << 8 | Int(pending[start + 1])
                guard pending.count >= 2 + length else { break }
                frames.append(Data(pending[(start + 2)..<(start + 2 + length)]))
                pending = Data(pending[(start + 2 + length)...])
            }
            return frames
        }
    }
}
