package pl.dmq.peering.feature.agents

import android.graphics.Paint
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.animation.core.withInfiniteAnimationFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import pl.dmq.peering.session.agent.AgentMesh
import pl.dmq.peering.ui.theme.PeeringColors

/** How finely each cell is cut, so the colours between four points read as smooth. */
private const val STEPS = 8

private fun hueOf(agentID: String): Color = when (agentID) {
    "claude" -> Color(0.84f, 0.45f, 0.31f)
    "codex" -> Color(0.36f, 0.72f, 0.62f)
    "gemini" -> Color(0.45f, 0.50f, 0.95f)
    "opencode" -> Color(0.78f, 0.68f, 0.40f)
    else -> PeeringColors.accent
}

/** The one place a hue beyond the state blue is allowed: behind a chat that has not started. */
@Composable
internal fun AgentBackdrop(agentID: String, modifier: Modifier = Modifier) {
    val still = rememberReducedMotion()
    var seconds by remember { mutableStateOf(0.0) }
    LaunchedEffect(still) {
        while (!still) withInfiniteAnimationFrameMillis { seconds = it / 1000.0 }
    }
    val colors = remember(agentID) { AgentMesh.mix.map { lerp(PeeringColors.backdrop, hueOf(agentID), it) } }
    Canvas(modifier.graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }) {
        drawMesh(AgentMesh.points(seconds), colors)
        // Gone before the suggestions start, so their text sits on the plain page.
        drawRect(Brush.verticalGradient(0f to Color.Black, 0.5f to Color.Black, 1f to Color.Transparent), blendMode = BlendMode.DstIn)
    }
}

private fun DrawScope.drawMesh(points: List<AgentMesh.Point>, colors: List<Color>) {
    val across = STEPS * (AgentMesh.COLUMNS - 1) + 1
    val down = STEPS * (AgentMesh.ROWS - 1) + 1
    val vertices = FloatArray(across * down * 2)
    val shades = IntArray(across * down)
    for (row in 0 until down) {
        for (column in 0 until across) {
            val cellX = minOf(column / STEPS, AgentMesh.COLUMNS - 2)
            val cellY = minOf(row / STEPS, AgentMesh.ROWS - 2)
            val u = (column - cellX * STEPS) / STEPS.toFloat()
            val v = (row - cellY * STEPS) / STEPS.toFloat()
            val topLeft = cellY * AgentMesh.COLUMNS + cellX
            val bottomLeft = topLeft + AgentMesh.COLUMNS
            val index = row * across + column
            vertices[index * 2] = size.width * mixed(u, v, points[topLeft].x, points[topLeft + 1].x, points[bottomLeft].x, points[bottomLeft + 1].x)
            vertices[index * 2 + 1] = size.height * mixed(u, v, points[topLeft].y, points[topLeft + 1].y, points[bottomLeft].y, points[bottomLeft + 1].y)
            shades[index] = lerp(lerp(colors[topLeft], colors[topLeft + 1], u), lerp(colors[bottomLeft], colors[bottomLeft + 1], u), v).toArgb()
        }
    }
    drawIntoCanvas { canvas ->
        // White under MODULATE leaves the vertex colours as they are.
        val paint = Paint().apply { color = android.graphics.Color.WHITE }
        val indices = gridIndices(across, down)
        canvas.nativeCanvas.drawVertices(
            android.graphics.Canvas.VertexMode.TRIANGLES,
            vertices.size, vertices, 0, null, 0, shades, 0, indices, 0, indices.size, paint,
        )
    }
}

private fun mixed(u: Float, v: Float, topLeft: Float, topRight: Float, bottomLeft: Float, bottomRight: Float): Float {
    val top = topLeft + (topRight - topLeft) * u
    val bottom = bottomLeft + (bottomRight - bottomLeft) * u
    return top + (bottom - top) * v
}

private fun gridIndices(across: Int, down: Int): ShortArray {
    val indices = ShortArray((across - 1) * (down - 1) * 6)
    var next = 0
    for (row in 0 until down - 1) {
        for (column in 0 until across - 1) {
            val a = row * across + column
            val b = a + across
            for (vertex in intArrayOf(a, a + 1, b, a + 1, b + 1, b)) indices[next++] = vertex.toShort()
        }
    }
    return indices
}
