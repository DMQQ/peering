package pl.dmq.peering.session.screen

/**
 * What tapping a desktop does while a mosaic is being picked. A tile is a live capture, so choosing a desktop moves
 * its screen there, and a screen is in the arrangement once.
 */
data class MosaicDesktopTap(val switches: Boolean, val toggles: Boolean) {
    companion object {
        fun of(picked: Boolean, current: Boolean): MosaicDesktopTap =
            MosaicDesktopTap(switches = !current, toggles = !picked || current)
    }
}
