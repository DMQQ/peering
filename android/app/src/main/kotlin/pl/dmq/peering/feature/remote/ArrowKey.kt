package pl.dmq.peering.feature.remote

import androidx.annotation.StringRes
import androidx.compose.ui.graphics.vector.ImageVector
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.SessionIcons

/** One of the four keys of [ArrowPad]. [keyCode] is the Mac's; a shell reads its own bytes. */
internal enum class ArrowKey(val keyCode: Int, @StringRes val label: Int) {
    UP(126, R.string.remote_arrow_up),
    LEFT(123, R.string.remote_arrow_left),
    DOWN(125, R.string.remote_arrow_down),
    RIGHT(124, R.string.remote_arrow_right),
    ;

    val icon: ImageVector
        get() = when (this) {
            UP -> SessionIcons.up
            LEFT -> SessionIcons.left
            DOWN -> SessionIcons.down
            RIGHT -> SessionIcons.right
        }
}
