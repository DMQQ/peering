package pl.dmq.peering.session.agent

import kotlin.math.sin

/**
 * The drifting mesh behind a chat that has not started: 3 by 4 points in a unit square, each with how much of the
 * agent's hue it takes. Corners and sides stay on their edges; what is inside, and how far down the sides reach, moves.
 */
object AgentMesh {
    const val COLUMNS = 3
    const val ROWS = 4

    data class Point(val x: Float, val y: Float)

    /** Row by row, how far each point's colour goes from the page towards the hue. */
    val mix: List<Float> = listOf(0.12f, 0.34f, 0.08f, 0.46f, 0.72f, 0.22f, 0.10f, 0.40f, 0.30f, 0f, 0f, 0f)

    fun points(seconds: Double): List<Point> {
        fun wave(speed: Double, phase: Double, reach: Float) = sin(seconds * speed + phase).toFloat() * reach
        return listOf(
            Point(0f, 0f), Point(0.5f + wave(0.41, 0.0, 0.28f), 0f), Point(1f, 0f),
            Point(0f, 0.33f + wave(0.53, 1.0, 0.12f)),
            Point(0.5f + wave(0.67, 2.0, 0.32f), 0.3f + wave(0.47, 3.0, 0.16f)),
            Point(1f, 0.33f + wave(0.37, 4.0, 0.12f)),
            Point(0f, 0.66f + wave(0.43, 5.0, 0.1f)),
            Point(0.5f + wave(0.59, 6.0, 0.3f), 0.66f + wave(0.71, 7.0, 0.14f)),
            Point(1f, 0.66f + wave(0.5, 8.0, 0.1f)),
            Point(0f, 1f), Point(0.5f, 1f), Point(1f, 1f),
        )
    }
}
