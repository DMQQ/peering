import RemoteCore

/// How much of a previewed file the phone keeps: a backstop against a Mac that sends more than it promised, so it cannot grow this phone's memory by the size of a file.
public enum RemoteFilePreviewLimit {
    public static let textBytes = 1024 * 1024

    /// The Mac's own cap and not a smaller one: half a JPEG is no picture at all, so this can only catch a Mac that stopped respecting its own.
    public static let drawnBytes = 8 * 1024 * 1024

    public static func bytes(for kind: RemoteFileKind) -> Int {
        kind.isDrawn ? drawnBytes : textBytes
    }

    /// Whether a piece of `count` bytes at `offset` ends inside the cap. One past it is dropped; the size on disk still says the file was cut short.
    public static func keeps(pieceAt offset: Int, count: Int, of kind: RemoteFileKind) -> Bool {
        guard offset >= 0, count >= 0 else { return false }
        let (end, overflowed) = offset.addingReportingOverflow(count)
        return !overflowed && end <= bytes(for: kind)
    }
}
