import CoreGraphics
import Observation

/// Holds the picture's viewport apart from the screen that shows it. `machine` changes on every frame of a move, so only the layers that travel with the picture may read it while drawing; everything else reads the facts below, which change only when their answer does.
@MainActor
@Observable
public final class PictureViewportStore {
    public var machine = PictureViewportMachine() {
        didSet { updateFacts() }
    }

    public private(set) var scene = PictureViewportMachine.Scene.empty
    public private(set) var caretIsReleased = false
    /// Past its own fit, which is what Reset zoom undoes.
    public private(set) var isZoomedIn = false
    /// Drawn larger than its pixels were fitted: a filled picture is, without any zoom.
    public private(set) var isEnlarged = false

    /// A hundredth of slack, so a return to the fit counts as fitted.
    private static let fittedScale: CGFloat = 1.01

    public init() {}

    private func updateFacts() {
        let zoom = machine.drawn.zoom
        if scene != machine.scene { scene = machine.scene }
        if caretIsReleased != machine.caretIsReleased { caretIsReleased = machine.caretIsReleased }
        if isZoomedIn != (zoom > Self.fittedScale) { isZoomedIn.toggle() }
        if isEnlarged != (machine.scene.baseScale * zoom > Self.fittedScale) { isEnlarged.toggle() }
    }
}
