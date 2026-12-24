package pl.dmq.peering.session.screen.viewport

/** The picture scaled by [zoom] about the canvas's centre, then moved by [pan]. */
data class PictureViewport(val zoom: Double = 1.0, val pan: ViewSize = ViewSize.ZERO)
