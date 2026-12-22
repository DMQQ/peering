import CoreGraphics

/// The joystick drawn under a dragging finger: mounted where the drag started, its knob following the finger as far as the rim.
public struct DragStick: Equatable, Sendable {
    public let origin: CGPoint
    /// From the middle of the stick to the middle of the knob.
    public let knob: CGSize
    public let isHeld: Bool

    public init(origin: CGPoint, finger: CGPoint?, travel: CGFloat) {
        self.origin = origin
        isHeld = finger != nil
        guard let finger else {
            knob = .zero
            return
        }
        let dx = finger.x - origin.x, dy = finger.y - origin.y
        let distance = (dx * dx + dy * dy).squareRoot()
        let scale = distance > travel ? travel / distance : 1
        knob = CGSize(width: dx * scale, height: dy * scale)
    }
}
