package pl.dmq.peering.ui.kit.computer

import android.graphics.Canvas
import android.graphics.Path
import android.graphics.RectF
import pl.dmq.peering.session.hosts.ComputerFrame

/**
 * The bodies of the machines, in the units of [ComputerLayout.CANVAS_WIDTH], for the app and its widgets alike. Light
 * falls from above on all of them. No maker's mark: the iPhone takes it from the system's symbols, which Android has not.
 */
internal class ComputerPainter(private val canvas: Canvas) {
    private val parts = GreyPainter(canvas)

    /** Draws [frame] with the canvas [width] wide. A current MacBook has a drawing of its own. */
    fun paint(frame: ComputerFrame, width: Float) {
        val saved = canvas.save()
        canvas.scale(width / ComputerLayout.CANVAS_WIDTH, width / ComputerLayout.CANVAS_WIDTH)
        when (frame) {
            ComputerFrame.MacBook, ComputerFrame.OlderMacBook -> olderMacBook()
            ComputerFrame.IMac -> iMac()
            ComputerFrame.MacMini -> macMini()
            ComputerFrame.WindowsPc -> windowsPc()
        }
        canvas.restoreToCount(saved)
    }

    private fun olderMacBook() = with(parts) {
        rounded(10f, 1f, 220f, 149f, 8f, Grey(0.80f, 0.46f))
        rounded(11.1f, 2.1f, 217.8f, 147.4f, 7f, Grey(0.02f))
        camera(120f, 7.6f)
        rect(26f, 147.6f, 188f, 1.6f, Grey(0.13f, 0.05f))

        val deck = roundedPath(0f, 149f, 240f, 7f, top = 0f, bottom = 5f)
        // The ends of the deck curve away from the light.
        fill(deck, Grey(listOf(0.42f, 0.78f, 0.84f, 0.84f, 0.78f, 0.42f), listOf(0f, 0.05f, 0.3f, 0.7f, 0.95f, 1f), Slope.ACROSS))
        fill(deck, Grey(listOf(0f, 0f, 0.42f), listOf(0f, 0.35f, 1f), isShade = true))
        rect(0f, 149f, 240f, 0.7f, Grey(0.95f))
        rounded(103f, 149f, 34f, 3f, top = 0f, bottom = 3f, Grey(0.34f, 0.60f))
    }

    private fun iMac() = with(parts) {
        val stand = stand(topLeft = 98f, topRight = 142f, bottomLeft = 92f, bottomRight = 148f, top = 126f, bend = 143f)
        fill(stand, Grey(listOf(0.50f, 0.74f, 0.80f, 0.74f, 0.50f), STAND_STOPS, Slope.ACROSS))
        // The display's own shadow on its stand.
        fill(stand, Grey(listOf(0.55f, 0.12f, 0f), listOf(0.08f, 0.42f, 0.8f), isShade = true))
        foot(82f, 152f, 76f, 3.2f)

        rounded(20f, 1f, 200f, 128f, 6f, Grey(listOf(0.70f, 0.82f, 0.62f), listOf(0f, 0.86f, 1f)))
        rounded(20.8f, 1.8f, 198.4f, 111.4f, top = 5.3f, bottom = 0f, Grey(0.02f))
        camera(120f, 4.5f)
        rect(20.8f, 113.2f, 198.4f, 0.6f, Grey(0.95f))
    }

    /** The top face turned to us, with the front edge and its ports under it. */
    private fun macMini() = with(parts) {
        val front = roundedPath(50f, 14f, 140f, 141f, top = 31f, bottom = 31f)
        fill(front, Grey(listOf(0.30f, 0.56f, 0.62f, 0.56f, 0.30f), listOf(0f, 0.2f, 0.5f, 0.8f, 1f), Slope.ACROSS))
        fill(front, Grey(listOf(0f, 0.10f, 0.42f), listOf(0.9f, 0.95f, 1f), isShade = true))
        for (x in listOf(92f, 104f)) rounded(x, 149f, 7f, 2.4f, 1.2f, Grey(0.07f, 0.16f))
        circle(144f, 149f, 2.4f, Grey(0.07f, 0.16f))
        circle(135.4f, 149.6f, 1.3f, Grey(0.95f))

        rounded(50f, 5f, 140f, 140f, 31f, Grey(0.90f, 0.58f))
        rounded(50.9f, 5.9f, 138.2f, 138.2f, 30.1f, Grey(listOf(0.78f, 0.69f, 0.57f), listOf(0f, 0.45f, 1f), Slope.SLANTED))
    }

    private fun windowsPc() = with(parts) {
        val neck = stand(topLeft = 66f, topRight = 90f, bottomLeft = 61f, bottomRight = 95f, top = 124f, bend = 144f)
        fill(neck, Grey(listOf(0.16f, 0.32f, 0.37f, 0.32f, 0.16f), STAND_STOPS, Slope.ACROSS))
        fill(neck, Grey(listOf(0.6f, 0.1f, 0f), listOf(0.1f, 0.45f, 0.8f), isShade = true))
        foot(46f, 151.8f, 64f, 3.4f, Grey(0.46f, 0.20f))
        rounded(2f, 28f, 152f, 99f, 4.5f, Grey(0.42f, 0.20f))
        rounded(2.8f, 28.8f, 150.4f, 97.4f, 3.8f, Grey(0.03f, 0.09f))
        rounded(72f, 124f, 12f, 0.9f, 0.45f, Grey(0.38f))
        tower()
    }

    private fun tower() = with(parts) {
        for (x in listOf(168f, 220f)) rounded(x, 151f, 12f, 4.2f, 1.5f, Grey(0.05f))
        rounded(162f, 8f, 76f, 144.6f, 5.5f, Grey(0.46f, 0.18f))
        rounded(162.8f, 8.8f, 74.4f, 143f, 4.8f, Grey(listOf(0.13f, 0.20f, 0.20f, 0.13f), listOf(0f, 0.12f, 0.88f, 1f), Slope.ACROSS))

        // The strip with the power button and the sockets.
        circle(170f, 15.4f, 9f, Grey(0.40f, 0.20f))
        circle(170.8f, 16.2f, 7.4f, Grey(0.10f, 0.16f))
        circle(173.6f, 19f, 1.8f, Grey(0.95f))
        for (x in listOf(203f, 215f)) rounded(x, 18f, 8.6f, 3.8f, 0.8f, Grey(0.03f, 0.08f))
        circle(227.4f, 18f, 3.8f, Grey(0.03f, 0.08f))

        rounded(169f, 31f, 62f, 113f, 3f, Grey(0.05f, 0.09f))
        fill(meshHoles(), Grey(0.27f, 0.17f))
    }

    private fun meshHoles() = Path().apply {
        for (row in 0 until 28) {
            for (column in 0 until 15) {
                val x = 172f + column * 4 + if (row % 2 == 0) 0 else 2
                if (x + HOLE >= 230f) continue
                val y = 33.4f + row * 3.95f
                addOval(RectF(x, y, x + HOLE, y + HOLE), Path.Direction.CW)
            }
        }
    }

    /** A leg that widens into its foot; [bend] is how far down its sides start to turn out. */
    private fun stand(topLeft: Float, topRight: Float, bottomLeft: Float, bottomRight: Float, top: Float, bend: Float) = Path().apply {
        moveTo(topLeft, top)
        lineTo(topRight, top)
        quadTo(topRight + 0.6f, bend, bottomRight, STAND_BOTTOM)
        lineTo(bottomLeft, STAND_BOTTOM)
        quadTo(topLeft - 0.6f, bend, topLeft, top)
        close()
    }

    private companion object {
        const val HOLE = 1.7f
        const val STAND_BOTTOM = 152.4f
        val STAND_STOPS = listOf(0f, 0.22f, 0.5f, 0.78f, 1f)
    }
}
