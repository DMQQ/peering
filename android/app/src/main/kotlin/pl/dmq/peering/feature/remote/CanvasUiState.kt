package pl.dmq.peering.feature.remote

import pl.dmq.peering.session.screen.pointer.DragStick
import pl.dmq.peering.session.screen.viewport.ViewPoint

/** A mosaic tile lifted by a long press: [held] follows the finger at [x], [y] and [target] is the place it would drop into. */
data class MosaicDrag(val held: Int, val target: Int, val x: Double, val y: Double)

/** The ring a tap on the picture leaves; [serial] tells one tap from the next in the same place. */
data class TapRing(val serial: Int, val at: ViewPoint)

/** What the canvas draws, in dp. */
data class CanvasUiState(
    /** The scale the picture is drawn at about the canvas centre, and how far that centre is moved. */
    val zoom: Double = 1.0,
    /** The zoom a person made, without the inset a fitted picture may be drawn at. */
    val magnification: Double = 1.0,
    val panX: Double = 0.0,
    val panY: Double = 0.0,
    /** The fitted picture at zoom 1, or null while its shape is unknown. */
    val picture: CanvasRect? = null,
    /** Where the picture is drawn once zoomed and panned. */
    val shown: CanvasRect? = null,
    val drag: MosaicDrag? = null,
    val stick: DragStick? = null,
    val tap: TapRing? = null,
    /** Where the computer's pointer is drawn. */
    val pointer: ViewPoint? = null,
    /** A button is down on the computer, by any of the ways there are to drag. */
    val holding: Boolean = false,
    /** The drag is one the person should be told about: locked, or a finger held on the picture. */
    val dragging: Boolean = false,
    /** A finger held on the picture is dragging. */
    val holdDragging: Boolean = false,
    /** Grows with each click made away from the picture, which the ring at the pointer flashes for. */
    val clicks: Int = 0,
    val buttonsHeld: Boolean = false,
    /** Grows with each notch turned beside the stick, which restarts its wait before it leaves. */
    val stickScrolls: Int = 0,
    /** Whether the frame clock has work. */
    val moving: Boolean = false,
    /** The person moved the picture while it followed the text caret. */
    val caretReleased: Boolean = false,
)
