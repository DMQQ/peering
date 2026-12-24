package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Test

class AgentMeshTest {
    @Test
    fun edgesStayOnTheEdgesWhileTheInsideDrifts() {
        val points = AgentMesh.points(12.5)
        assertEquals(AgentMesh.COLUMNS * AgentMesh.ROWS, points.size)
        assertEquals(AgentMesh.mix.size, points.size)
        for (row in 0 until AgentMesh.ROWS) {
            assertEquals(0f, points[row * 3].x, 0f)
            assertEquals(1f, points[row * 3 + 2].x, 0f)
        }
        assertEquals(listOf(0f, 0f, 0f), points.take(3).map { it.y })
        assertEquals(listOf(1f, 1f, 1f), points.takeLast(3).map { it.y })
    }

    @Test
    fun theMiddlePointFollowsItsWave() {
        val middle = AgentMesh.points(0.0)[4]
        assertEquals(0.5f + 0.9092974f * 0.32f, middle.x, 0.0001f)
        assertEquals(0.3f + 0.14112f * 0.16f, middle.y, 0.0001f)
    }
}
