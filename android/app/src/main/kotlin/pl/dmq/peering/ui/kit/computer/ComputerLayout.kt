package pl.dmq.peering.ui.kit.computer

import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.ui.kit.MacMetrics

/** How large a drawn computer is, and where in it the wallpaper goes. Sizes are in the unit of the display width given. */
internal data class ComputerLayout(val size: Size, val focus: Rect) {
    companion object {
        /** The page every drawing but the MacBook's is laid out on; the MacBook keeps its own measures and fills the same width. */
        const val CANVAS_WIDTH = 240f
        const val CANVAS_HEIGHT = 157f

        /** The MacBook's screen on that page, which makes a drawing given a MacBook's screen width as wide as the MacBook. */
        const val MACBOOK_SCREEN_WIDTH = 218f

        /** [displayWidth] is the display's width on a MacBook. The others are drawn as wide overall. */
        fun of(frame: ComputerFrame, displayWidth: Float): ComputerLayout {
            if (frame == ComputerFrame.MacBook) return macBook(displayWidth)
            val unit = displayWidth / MACBOOK_SCREEN_WIDTH
            val focus = focusOnCanvas(frame)
            return ComputerLayout(
                Size(CANVAS_WIDTH * unit, CANVAS_HEIGHT * unit),
                Rect(focus.left * unit, focus.top * unit, focus.right * unit, focus.bottom * unit),
            )
        }

        private fun macBook(displayWidth: Float): ComputerLayout {
            val bezel = displayWidth * MacMetrics.BEZEL
            val lidWidth = displayWidth + bezel * 2
            val height = displayWidth / MacMetrics.ASPECT
            val width = lidWidth * MacMetrics.BASE_OVERHANG
            val left = (width - displayWidth) / 2
            return ComputerLayout(
                Size(width, height + bezel * 2 + lidWidth * MacMetrics.BASE_HEIGHT),
                Rect(left, bezel, left + displayWidth, bezel + height),
            )
        }

        /** Where the wallpaper is drawn. A Mac mini has no screen, so its whole box stands in for one. */
        private fun focusOnCanvas(frame: ComputerFrame): Rect = when (frame) {
            ComputerFrame.MacBook -> box(11f, 6f, MACBOOK_SCREEN_WIDTH, 139f)
            ComputerFrame.OlderMacBook -> box(20f, 13f, 200f, 125f)
            ComputerFrame.IMac -> box(26f, 7f, 188f, 103f)
            ComputerFrame.MacMini -> box(50f, 5f, 140f, 140f)
            ComputerFrame.WindowsPc -> box(5.2f, 31.2f, 145.6f, 91.4f)
        }

        private fun box(left: Float, top: Float, width: Float, height: Float) = Rect(left, top, left + width, top + height)
    }
}
