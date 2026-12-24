package pl.dmq.peering.feature.onboarding

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import kotlinx.coroutines.delay

private const val STEP_MS = 16L

/** How many letters at the front are still coming up. */
private const val TAIL = 12

/** Text that writes itself out as a model's reply does, the newest letters still faint. All of it is laid out from the start, so nothing under it moves. */
@Composable
internal fun StreamingText(text: String, isActive: Boolean, style: TextStyle, color: Color, modifier: Modifier = Modifier, delayMillis: Long = 0) {
    val moves = rememberMoves()
    var revealed by remember(text) { mutableIntStateOf(0) }
    LaunchedEffect(text, isActive) {
        revealed = 0
        if (!isActive) return@LaunchedEffect
        delay(delayMillis)
        while (revealed < text.length + TAIL) {
            revealed++
            delay(STEP_MS)
        }
    }
    val shown = buildAnnotatedString {
        text.forEachIndexed { index, letter ->
            val age = if (moves) ((revealed - index).toFloat() / TAIL).coerceIn(0f, 1f) else 1f
            withStyle(SpanStyle(color = color.copy(alpha = color.alpha * age))) { append(letter) }
        }
    }
    Text(shown, style = style, modifier = modifier.clearAndSetSemantics { contentDescription = text })
}
