import CoreGraphics

/// Where a notice that arrives over whatever screen is showing (a file the Mac sent) sits along the top: under a bar that crosses the middle, between columns that stand at the sides.
public struct TopNoticePlacement: Equatable, Sendable {
    public let top: CGFloat
    public let minX: CGFloat
    public let width: CGFloat

    public init(top: CGFloat, minX: CGFloat, width: CGFloat) {
        self.top = top
        self.minX = minX
        self.width = width
    }

    /// Everything is in one coordinate space. An obstacle outside `bounds` is ignored: a frame reported in the other orientation outlives the turn.
    public static func placement(
        in bounds: CGRect,
        clearOf obstacles: [CGRect],
        maximumWidth: CGFloat,
        margin: CGFloat = 12,
        gap: CGFloat = 6
    ) -> TopNoticePlacement {
        let inTheWay = obstacles.filter { !$0.isEmpty && $0.intersects(bounds) }
        let bars = inTheWay.filter { $0.minX < bounds.midX && $0.maxX > bounds.midX }
        let top = bars.reduce(bounds.minY + gap) { max($0, $1.maxY + gap) }

        var leading = bounds.minX + margin
        var trailing = bounds.maxX - margin
        // A column counts only if it reaches down to where the notice will be.
        for column in inTheWay where column.maxY > top && !(column.minX < bounds.midX && column.maxX > bounds.midX) {
            if column.midX < bounds.midX {
                leading = max(leading, column.maxX + gap)
            } else {
                trailing = min(trailing, column.minX - gap)
            }
        }
        let room = max(0, trailing - leading)
        let width = min(maximumWidth, room)
        return TopNoticePlacement(top: top, minX: leading + (room - width) / 2, width: width)
    }
}
