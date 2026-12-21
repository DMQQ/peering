import CoreGraphics

/// Where a window belongs when the display under it gets smaller. macOS shortens a window that is too tall and leaves one that is too wide, so a 1920 wide window on a 960 wide display kept its width and streamed as a strip.
public enum WindowFit {
    /// `frame` made no larger than `bounds` and moved inside it, or `nil` when it already fits.
    public static func fitted(_ frame: CGRect, into bounds: CGRect) -> CGRect? {
        let size = CGSize(width: min(frame.width, bounds.width), height: min(frame.height, bounds.height))
        let origin = CGPoint(
            x: min(max(frame.minX, bounds.minX), bounds.maxX - size.width),
            y: min(max(frame.minY, bounds.minY), bounds.maxY - size.height)
        )
        let result = CGRect(origin: origin, size: size)
        return result == frame ? nil : result
    }
}
