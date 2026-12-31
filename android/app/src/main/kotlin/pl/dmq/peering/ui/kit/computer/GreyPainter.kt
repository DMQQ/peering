package pl.dmq.peering.ui.kit.computer

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import kotlin.math.roundToInt

/** Which way a [Grey] runs over the part it fills. */
internal enum class Slope { DOWN, ACROSS, SLANTED }

/** A gradient of greys over one part. A shade is black at those opacities. */
internal class Grey(private val levels: List<Float>, private val stops: List<Float>, val slope: Slope = Slope.DOWN, private val isShade: Boolean = false) {
    constructor(top: Float, bottom: Float = top) : this(listOf(top, bottom), listOf(0f, 1f))

    fun shader(box: RectF): Shader {
        val startX = if (slope == Slope.DOWN) box.centerX() else box.left
        val endX = if (slope == Slope.DOWN) box.centerX() else box.right
        val startY = if (slope == Slope.ACROSS) box.centerY() else box.top
        val endY = if (slope == Slope.ACROSS) box.centerY() else box.bottom
        return LinearGradient(startX, startY, endX, endY, levels.map(::colour).toIntArray(), stops.toFloatArray(), Shader.TileMode.CLAMP)
    }

    private fun colour(level: Float): Int {
        val value = (level * 255).roundToInt()
        return if (isShade) Color.argb(value, 0, 0, 0) else Color.rgb(value, value, value)
    }
}

/** The parts a [ComputerPainter] is put together from, filled and never stroked. */
internal class GreyPainter(private val canvas: Canvas) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)

    fun fill(path: Path, grey: Grey) {
        val box = RectF()
        path.computeBounds(box, true)
        paint.shader = grey.shader(box)
        canvas.drawPath(path, paint)
    }

    fun rect(x: Float, y: Float, width: Float, height: Float, grey: Grey) = rounded(x, y, width, height, 0f, grey)

    fun rounded(x: Float, y: Float, width: Float, height: Float, radius: Float, grey: Grey) = rounded(x, y, width, height, radius, radius, grey)

    fun rounded(x: Float, y: Float, width: Float, height: Float, top: Float, bottom: Float, grey: Grey) = fill(roundedPath(x, y, width, height, top, bottom), grey)

    fun circle(x: Float, y: Float, diameter: Float, grey: Grey) =
        fill(Path().apply { addOval(RectF(x, y, x + diameter, y + diameter), Path.Direction.CW) }, grey)

    fun camera(x: Float, y: Float) {
        circle(x - 1.1f, y - 1.1f, 2.2f, Grey(0.16f))
        circle(x - 0.5f, y - 0.5f, 1f, Grey(0.30f))
    }

    fun foot(x: Float, y: Float, width: Float, height: Float, grey: Grey = Grey(0.88f, 0.50f)) = rounded(x, y, width, height, top = 2.4f, bottom = 1f, grey)
}

internal fun roundedPath(x: Float, y: Float, width: Float, height: Float, top: Float, bottom: Float): Path = Path().apply {
    addRoundRect(RectF(x, y, x + width, y + height), floatArrayOf(top, top, top, top, bottom, bottom, bottom, bottom), Path.Direction.CW)
}
