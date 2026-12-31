package pl.dmq.peering.ui.kit.computer

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.session.hosts.HostPicture
import pl.dmq.peering.ui.kit.MacDrawing

/** What every paired computer is drawn as, by device ID. */
internal val LocalHostPictures = compositionLocalOf<Map<String, HostPicture>> { emptyMap() }

/** What the computer on screen is drawn as. */
internal val LocalComputerFrame = compositionLocalOf { ComputerFrame.MacBook }

@Composable
internal fun computerFrameOf(hostId: String?): ComputerFrame = LocalHostPictures.current[hostId]?.shown ?: ComputerFrame.MacBook

/** Draws [content] with [hostId] as the computer on screen. */
@Composable
internal fun ShowingComputer(hostId: String?, content: @Composable () -> Unit) =
    CompositionLocalProvider(LocalComputerFrame provides computerFrameOf(hostId), content = content)

/** A host drawn as the computer it is, with [screen] on its display, or over its lid where it has none. [displayWidth] is the display's width on a MacBook; the others are as wide overall. */
@Composable
internal fun ComputerPicture(
    frame: ComputerFrame,
    displayWidth: Dp,
    modifier: Modifier = Modifier,
    shadowed: Boolean = true,
    screen: @Composable () -> Unit,
) {
    if (frame == ComputerFrame.MacBook) {
        MacDrawing(displayWidth, modifier, shadowed, screen)
        return
    }
    val layout = ComputerLayout.of(frame, displayWidth.value)
    val corner = (if (frame.hasScreen) SCREEN_CORNER else LID_CORNER) * layout.size.width / ComputerLayout.CANVAS_WIDTH
    Box(modifier.size(layout.size.width.dp, layout.size.height.dp)) {
        Canvas(Modifier.matchParentSize()) { drawIntoCanvas { ComputerPainter(it.nativeCanvas).paint(frame, size.width) } }
        Box(
            Modifier.offset(layout.focus.left.dp, layout.focus.top.dp)
                .size(layout.focus.width.dp, layout.focus.height.dp)
                .clip(RoundedCornerShape(corner.dp)),
        ) { screen() }
    }
}

private const val SCREEN_CORNER = 1.2f
private const val LID_CORNER = 31f
