package pl.dmq.peering.session.screen.viewport

/** Canvas units are dp, the counterpart of iOS points. */
data class ViewPoint(val x: Double, val y: Double)

data class ViewSize(val width: Double, val height: Double) {
    companion object {
        val ZERO = ViewSize(0.0, 0.0)
    }
}

data class ViewRect(val left: Double, val top: Double, val width: Double, val height: Double) {
    val right: Double get() = left + width
    val bottom: Double get() = top + height
    val midX: Double get() = left + width / 2
    val midY: Double get() = top + height / 2

    fun contains(point: ViewPoint): Boolean = point.x >= left && point.x < right && point.y >= top && point.y < bottom
}
