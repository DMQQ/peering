/// Which display a desktop switch moves, so the host can photograph the desktop it is about to leave.
public enum DepartingDisplay {
    /// - Parameters:
    ///   - requested: the display a command named, or nil for a relative step.
    ///   - pointer: the display under the pointer, which is the one a relative step moves.
    /// - Returns: nil when a named display is not among `available`, so nothing is photographed under a wrong desktop.
    public static func choose(available: [UInt32], requested: UInt32?, pointer: UInt32) -> UInt32? {
        if let requested { return available.contains(requested) ? requested : nil }
        return available.contains(pointer) ? pointer : available.first
    }
}
