package pl.dmq.peering.session.screen.viewport

/** The part of simultaneous pinch and pan arbitration that does not depend on the recognizer. */
object CanvasGestureRouting {
    enum class PinchPhase { BEGAN, CHANGED, ENDED, CANCELLED, FAILED }

    data class TwoFingerPanDecision(val resetsRecognizerTranslation: Boolean, val translation: ViewSize?)

    /** Only began and changed may move the canvas: a terminal callback can carry the last, stale scale. */
    fun pinchScale(phase: PinchPhase, scale: Double): Double? =
        scale.takeIf { (phase == PinchPhase.BEGAN || phase == PinchPhase.CHANGED) && it != 1.0 }

    fun shouldDeliverTwoFingerPan(whilePinching: Boolean, suppressingAfterPinch: Boolean): Boolean =
        !whilePinching && !suppressingAfterPinch

    /** The simultaneous pan owns shared finger movement while pinch owns scale, so one delta is never applied twice. */
    fun pinchPanTranslation(translation: ViewSize, suppressingAfterPinch: Boolean): ViewSize? =
        translation.takeIf { !suppressingAfterPinch && it != ViewSize.ZERO }

    /** The pan's copy is thrown away during a pinch: if the pinch ends first it would otherwise replay the gesture. */
    fun twoFingerPan(translation: ViewSize, whilePinching: Boolean): TwoFingerPanDecision =
        TwoFingerPanDecision(true, translation.takeIf { !whilePinching && it != ViewSize.ZERO })
}
