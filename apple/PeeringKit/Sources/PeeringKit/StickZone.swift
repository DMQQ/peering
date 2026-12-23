import CoreGraphics

/// The floating joystick is kept to the lower corners, where the thumbs rest: anywhere on the picture, it came up under a finger that meant to tap there.
public enum StickZone {
    static let widthShare: CGFloat = 0.3
    static let topShare: CGFloat = 0.45

    public static func allows(_ origin: CGPoint, canvas: CGSize) -> Bool {
        let fromSide = min(origin.x, canvas.width - origin.x)
        return fromSide <= canvas.width * widthShare && origin.y >= canvas.height * topShare
    }

    public static func hits(_ point: CGPoint, stickAt origin: CGPoint, diameter: CGFloat) -> Bool {
        hypot(point.x - origin.x, point.y - origin.y) <= diameter / 2
    }

    /// The centre of the click buttons: across the screen from the stick, level with it, and wholly on screen.
    public static func clickButtons(for origin: CGPoint, canvas: CGSize, size: CGSize) -> CGPoint {
        CGPoint(
            x: min(max(canvas.width - origin.x, size.width / 2), canvas.width - size.width / 2),
            y: min(max(origin.y, size.height / 2), canvas.height - size.height / 2)
        )
    }
}
