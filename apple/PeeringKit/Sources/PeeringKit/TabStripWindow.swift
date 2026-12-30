import CoreGraphics

/// Which names a strip shows when it has room for two of its tabs, as the place of the first, in tabs. It moves only when the bubble reaches an edge.
public enum TabStripWindow {
    /// While the bubble is on its way: the window kept so far, pushed along by the bubble.
    public static func start(kept: CGFloat, bubble: CGFloat, count: Int) -> CGFloat {
        let last = CGFloat(count - 1)
        let bubble = min(max(bubble, 0), last)
        return min(max(min(max(kept, bubble - 1), bubble), 0), last - 1)
    }

    /// Once the bubble rests on a tab: whole tabs only, or a name is left cut off at the edge.
    public static func resting(kept: CGFloat, tab: Int, count: Int) -> CGFloat {
        start(kept: kept.rounded(.down), bubble: CGFloat(tab), count: count)
    }
}
