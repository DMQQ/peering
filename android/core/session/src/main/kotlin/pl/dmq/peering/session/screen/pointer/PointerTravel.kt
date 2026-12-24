package pl.dmq.peering.session.screen.pointer

object PointerTravel {
    /** Past this width a catalogue size is taken to be pixels of a 2x panel. */
    const val WIDEST_POINT_WIDTH = 2560.0

    /**
     * A MacBook display is reported in points already and a larger one in pixels, so only a size past
     * [WIDEST_POINT_WIDTH] is halved. Halving always makes the drawn cursor run twice as far as the real pointer.
     */
    fun pointSize(picture: ScreenSize): ScreenSize =
        if (picture.width > WIDEST_POINT_WIDTH) ScreenSize(picture.width / 2, picture.height / 2) else picture
}
