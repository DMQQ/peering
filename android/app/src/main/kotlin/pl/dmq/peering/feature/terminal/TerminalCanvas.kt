package pl.dmq.peering.feature.terminal

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.State
import androidx.compose.runtime.produceState
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import android.provider.Settings
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.toSize
import kotlinx.coroutines.delay
import pl.dmq.peering.session.terminal.LogScroll
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.flow.StateFlow
import pl.dmq.peering.session.terminal.screen.ScreenSnapshot
import pl.dmq.peering.session.terminal.screen.StyledRun
import pl.dmq.peering.ui.theme.PeeringColors

private fun styleFor(fontSize: Int) =
    TextStyle(fontFamily = FontFamily.Monospace, fontSize = fontSize.sp, lineHeight = (fontSize * 1.2f).sp, color = PeeringColors.ink)
private const val DIM_ALPHA = 0.6f
private const val WIDTH_SAMPLE = 20
private const val TEXT_CACHE = 512
private const val BLINK_MS = 550L
private const val CURSOR_ALPHA = 0.65f
private val BOTTOM_SLACK = 24.dp

/**
 * Draws a screen in monospaced text, 12 dp in from every edge like the iPhone's log, lines unwrapped. The frame is read
 * only while drawing, so output redraws this canvas and recomposes nothing. It reports the grid that fits so the shell
 * can be told, follows the bottom unless scrolled up, and blinks the cursor while [showsCursor]. A tap and a downward
 * drag are for the caller, which raises and puts away the keyboard.
 */
@Composable
fun TerminalCanvas(
    frames: StateFlow<ScreenSnapshot>,
    typing: Boolean,
    showsCursor: Boolean,
    modifier: Modifier = Modifier,
    onGrid: ((columns: Int, rows: Int) -> Unit)? = null,
    onTap: (() -> Unit)? = null,
    onPullDown: (() -> Unit)? = null,
    fontSize: Int = TerminalTextSize.REGULAR.points,
) {
    val frame = frames.collectAsState()
    val cellStyle = remember(fontSize) { styleFor(fontSize) }
    val measurer = rememberTextMeasurer(cacheSize = TEXT_CACHE)
    val cell = remember(measurer, cellStyle) {
        val measured = measurer.measure("M".repeat(WIDTH_SAMPLE), cellStyle).size
        Size(measured.width / WIDTH_SAMPLE.toFloat(), measured.height.toFloat())
    }
    var size by remember { mutableStateOf(IntSize.Zero) }
    val scroll = remember(frames) { LogViewport() }
    val columns = (size.width / cell.width).toInt()
    val rows = (size.height / cell.height).toInt()
    val lit = rememberCursorBlink()
    val isTyping by rememberUpdatedState(typing)
    val slack = with(LocalDensity.current) { BOTTOM_SLACK.toPx() }

    LaunchedEffect(columns, rows) {
        if (columns > 0 && rows > 0) onGrid?.invoke(columns, rows)
    }
    LaunchedEffect(frames, cell) {
        var lines = frames.value.lines.size
        frames.collect {
            scroll.fromBottom = LogScroll.follow(scroll.fromBottom, (it.lines.size - lines) * cell.height, slack, isTyping)
            lines = it.lines.size
        }
    }
    LaunchedEffect(typing) { if (typing) scroll.fromBottom = 0f }

    Canvas(
        modifier = modifier
            .fillMaxSize()
            .logGestures(cell, onTap, onPullDown) { amount, view -> scroll.drag(amount, frame.value, cell, view) }
            .padding(12.dp)
            .onSizeChanged { size = it }
            .clipToBounds(),
    ) {
        val snapshot = frame.value
        val top = scroll.top(snapshot, cell, this.size)
        drawScreen(snapshot, measurer, cell, cellStyle, Offset(-scroll.fromLeft, top))
        if (showsCursor && snapshot.cursorVisible && lit.value) {
            val at = Offset(snapshot.cursorColumn * cell.width - scroll.fromLeft, top + snapshot.cursorLine * cell.height)
            drawRect(PeeringColors.ink.copy(alpha = CURSOR_ALPHA), topLeft = at, size = cell)
        }
    }
}

/** Drags scroll, and a downward one also puts the keyboard away. */
@Composable
private fun Modifier.logGestures(
    cell: Size,
    onTap: (() -> Unit)?,
    onPullDown: (() -> Unit)?,
    onDrag: (amount: Offset, view: Size) -> Unit,
): Modifier {
    val pull by rememberUpdatedState(onPullDown)
    val tap by rememberUpdatedState(onTap)
    return pointerInput(cell) {
        detectDragGestures { _, amount ->
            if (amount.y > 0) pull?.invoke()
            onDrag(amount, size.toSize())
        }
    }.pointerInput(cell) { detectTapGestures(onTap = { tap?.invoke() }) }
}

/** Where the log is scrolled to, up from its last line and in from its left edge. */
private class LogViewport {
    var fromBottom by mutableFloatStateOf(0f)
    var fromLeft by mutableFloatStateOf(0f)

    /** The y of the first line. A log shorter than the view starts at its top. */
    fun top(snapshot: ScreenSnapshot, cell: Size, view: Size): Float {
        val over = (snapshot.lines.size * cell.height - view.height).coerceAtLeast(0f)
        return fromBottom.coerceAtMost(over) - over
    }

    fun drag(amount: Offset, snapshot: ScreenSnapshot, cell: Size, view: Size) {
        val over = (snapshot.lines.size * cell.height - view.height).coerceAtLeast(0f)
        fromBottom = (fromBottom + amount.y).coerceIn(0f, over)
        val widest = snapshot.lines.maxOfOrNull { line -> line.runs.sumOf { it.text.codePointCount(0, it.text.length) } } ?: 0
        fromLeft = (fromLeft - amount.x).coerceIn(0f, (widest * cell.width - view.width).coerceAtLeast(0f))
    }
}

/** True while the blinking cursor is lit; steady where animations are turned off. */
@Composable
private fun rememberCursorBlink(): State<Boolean> {
    val context = LocalContext.current
    val still = remember(context) { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    return produceState(true, still) {
        value = true
        while (!still) {
            delay(BLINK_MS)
            value = !value
        }
    }
}

private fun DrawScope.drawScreen(snapshot: ScreenSnapshot, measurer: TextMeasurer, cell: Size, cellStyle: TextStyle, origin: Offset) {
    val first = (-origin.y / cell.height).toInt().coerceAtLeast(0)
    val last = minOf(snapshot.lines.size, first + (size.height / cell.height).toInt() + 2)
    for (index in first until last) {
        val y = origin.y + index * cell.height
        var x = origin.x
        for (run in snapshot.lines[index].runs) {
            val width = run.text.codePointCount(0, run.text.length) * cell.width
            drawRun(run, measurer, cellStyle, Offset(x, y), Size(width, cell.height))
            x += width
        }
    }
}

private fun DrawScope.drawRun(
    run: StyledRun,
    measurer: TextMeasurer,
    cellStyle: TextStyle,
    at: Offset,
    box: Size,
) {
    val background = TerminalPalette.resolve(run.background, Color.Transparent)
    if (background != Color.Transparent) drawRect(background, topLeft = at, size = box)
    var color = TerminalPalette.resolve(run.foreground, PeeringColors.ink)
    if (run.dim) color = color.copy(alpha = DIM_ALPHA)
    val style = cellStyle.copy(color = color, fontWeight = if (run.bold) FontWeight.Bold else FontWeight.Normal)
    drawText(measurer, run.text, topLeft = at, style = style, softWrap = false)
}
