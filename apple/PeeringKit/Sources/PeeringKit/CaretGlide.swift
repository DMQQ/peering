import Foundation

/// The picture's way to where following the caret wants it: a spring each for the zoom and the two directions of the pan. A new target is taken up mid-glide with the speed already gathered, so typing reads as one movement; started afresh for every caret, the picture stepped along in small separate moves.
public struct CaretGlide: Sendable {
    /// The springs' period in seconds. Replaying typing recorded in Chrome and TextEdit at 0.42 the glide's speed rose and fell by a third with each keystroke; at 0.6 by a quarter,
    /// while a jump to a field across the screen still arrives in about a quarter of a second.
    static let response = 0.6

    private var zoom: SpringChase
    private var across: SpringChase
    private var down: SpringChase

    public init(from viewport: PictureViewport) {
        zoom = SpringChase(value: Double(viewport.zoom))
        across = SpringChase(value: Double(viewport.pan.width))
        down = SpringChase(value: Double(viewport.pan.height))
    }

    /// Advances by `seconds` toward `target`: the viewport to draw, which is the target itself once the glide has come to rest on it.
    public mutating func step(toward target: PictureViewport, by seconds: Double) -> (viewport: PictureViewport, isSettled: Bool) {
        zoom.step(toward: Double(target.zoom), by: seconds, response: Self.response)
        across.step(toward: Double(target.pan.width), by: seconds, response: Self.response)
        down.step(toward: Double(target.pan.height), by: seconds, response: Self.response)
        let isSettled = zoom.hasSettled(at: Double(target.zoom), within: 0.001)
            && across.hasSettled(at: Double(target.pan.width), within: 0.25)
            && down.hasSettled(at: Double(target.pan.height), within: 0.25)
        if isSettled { return (target, true) }
        return (PictureViewport(zoom: CGFloat(zoom.value), pan: CGSize(width: across.value, height: down.value)), false)
    }
}
