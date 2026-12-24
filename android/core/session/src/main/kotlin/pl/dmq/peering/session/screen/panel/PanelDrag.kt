package pl.dmq.peering.session.screen.panel

/** The handle of a panel being dragged. Travel is in dp, downwards positive. */
object PanelDrag {
    private const val STRETCH_LIMIT = 36.0
    private const val STRETCH_FACTOR = 0.55
    private const val CLOSING_TRAVEL = 60.0
    private const val CLOSING_PREDICTED = 90.0
    private const val PROJECTION_SECONDS = 0.2

    /** Down follows the finger; up past the open position gives a little and then holds. */
    fun offset(travel: Double): Double =
        if (travel >= 0) travel else -(1 - 1 / (-travel * STRETCH_FACTOR / STRETCH_LIMIT + 1)) * STRETCH_LIMIT

    /** [velocity] is dp per second at release. */
    fun closes(travel: Double, velocity: Double): Boolean =
        travel > CLOSING_TRAVEL || travel + velocity * PROJECTION_SECONDS > CLOSING_PREDICTED
}
