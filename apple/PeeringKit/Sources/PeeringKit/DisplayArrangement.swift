import CoreGraphics

/// Where the other displays belong when one display is switched to a mode with a different size in points.
/// macOS lays displays out in points, so a smaller mode leaves a gap beside it and a larger one an overlap, and the system's own repair of that moved the neighbours and did not put them back.
public enum DisplayArrangement {
    /// Each other display's origin after `frame`'s display takes `size`: those beside it on the right, or below it, move by the change in width or height so they keep touching the same edge. The ones on its left and above touch an edge that does not move.
    public static func origins(
        of others: [(id: UInt32, frame: CGRect)],
        afterResizing frame: CGRect,
        to size: CGSize
    ) -> [UInt32: CGPoint] {
        let shift = CGSize(width: size.width - frame.width, height: size.height - frame.height)
        var origins: [UInt32: CGPoint] = [:]
        for other in others {
            var origin = other.frame.origin
            if other.frame.minX >= frame.maxX - 0.5 { origin.x += shift.width }
            if other.frame.minY >= frame.maxY - 0.5 { origin.y += shift.height }
            origins[other.id] = origin
        }
        return origins
    }
}
