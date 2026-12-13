/// Which queued datagrams carry live data, sound or a pointer move, that is worth less than nothing once late. A sound frame too big for one datagram goes out as chunks whose outer kind is `videoChunk` and whose body starts with the frame's own kind, so the purge must look one byte further in: checking only the outer kind left every chunked sound frame in the queue, to play late.
public enum LiveDatagram {
    /// The frame header is four bytes of length, then the kind; a chunk's body then starts with the kind of the frame it is a piece of.
    private static let kindOffset = 4
    private static let chunkedKindOffset = 5

    public static func isLive(_ bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        guard bytes.count > kindOffset else { return false }
        let kind = bytes[kindOffset]
        if isLiveKind(kind) { return true }
        guard kind == MessageKind.videoChunk.rawValue, bytes.count > chunkedKindOffset else { return false }
        return bytes[chunkedKindOffset] == MessageKind.audioFrame.rawValue
    }

    private static func isLiveKind(_ kind: UInt8) -> Bool {
        kind == MessageKind.audioFrame.rawValue || kind == MessageKind.directCommand.rawValue
    }
}
