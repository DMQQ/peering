package pl.dmq.peering.session.screen.gesture

import pl.dmq.peering.session.screen.viewport.ViewPoint
import pl.dmq.peering.session.screen.viewport.ViewSize

/** What fingers on the picture amounted to. Positions and travel are dp on the canvas. */
sealed interface TouchGesture {
    data class Tap(val at: ViewPoint) : TouchGesture
    data class SecondaryTap(val at: ViewPoint) : TouchGesture

    /** One finger moving with nothing held. */
    data class Drag(val delta: ViewSize) : TouchGesture

    /** A dragging finger's start and place, for the stick drawn under it; [finger] is null once it lifted. */
    data class Stick(val origin: ViewPoint, val finger: ViewPoint?) : TouchGesture

    data class HoldStart(val at: ViewPoint) : TouchGesture
    data class HoldMove(val at: ViewPoint, val delta: ViewSize) : TouchGesture
    data object HoldEnd : TouchGesture

    /** Two fingers began to travel together. */
    data class PairStart(val at: ViewPoint) : TouchGesture
    data class PairDrag(val delta: ViewSize) : TouchGesture

    /** [factor] is relative to the last step, [drift] is how far the fingers' middle moved in it. */
    data class Pinch(val factor: Double, val centre: ViewPoint, val drift: ViewSize) : TouchGesture
    data object PinchEnd : TouchGesture

    /** Three or four fingers lifted after travelling this far. */
    data class Swipe(val travel: ViewSize) : TouchGesture

    data class LiftStart(val at: ViewPoint) : TouchGesture
    data class LiftMove(val at: ViewPoint) : TouchGesture
    data object LiftEnd : TouchGesture
}
