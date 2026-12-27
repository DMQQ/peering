/// Whether a capture the record calls running is believed when a client attaches to it.
public enum SilentCapture {
    public static let bound: Duration = .seconds(3)

    /// - Parameter quietFor: how long since the stream last handed over a sample, or since it started when it has handed over none. Nil when the source cannot say (an arrangement, a generated stream).
    public static func isSilent(quietFor: Duration?) -> Bool {
        guard let quietFor else { return false }
        return quietFor > bound
    }
}
