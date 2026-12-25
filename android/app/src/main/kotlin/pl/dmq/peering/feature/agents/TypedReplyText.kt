package pl.dmq.peering.feature.agents

import android.os.SystemClock
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import pl.dmq.peering.session.agent.TypedReply
import pl.dmq.peering.ui.theme.PeeringColors

private const val CURSOR = "cursor"

private fun seconds(): Double = SystemClock.uptimeMillis() / 1000.0

/** A reply while it arrives: inline markdown only, new words fading in, a cursor after them. [typed] outlives the row. */
@Composable
internal fun TypedReplyText(source: String, typed: TypedReply, modifier: Modifier = Modifier) {
    val rendered = remember(source) { MarkdownRenderer.renderInline(source) }
    val starts = remember(rendered) { TypedReply.tokenStarts(rendered.text) }
    remember(starts.size) { typed.advance(starts.size, seconds()) }
    val still = rememberReducedMotion()
    var now by remember { mutableDoubleStateOf(seconds()) }
    LaunchedEffect(typed, still, rendered) {
        do {
            withFrameNanos { now = seconds() }
        } while (!still || !typed.isSettled(now))
    }
    val cursorOpacity = if (still) 1f else typed.cursorOpacity(now)
    Text(
        text = faded(rendered, starts, typed, now),
        modifier = modifier,
        style = MaterialTheme.typography.bodyLarge,
        color = PeeringColors.ink,
        inlineContent = mapOf(
            CURSOR to InlineTextContent(Placeholder(0.6.em, 0.9.em, PlaceholderVerticalAlign.TextCenter)) {
                Box(Modifier.fillMaxSize().padding(start = 4.dp).alpha(cursorOpacity).background(PeeringColors.ink, CircleShape))
            },
        ),
    )
}

private fun faded(rendered: AnnotatedString, starts: List<Int>, typed: TypedReply, now: Double) = buildAnnotatedString {
    append(rendered)
    starts.forEachIndexed { token, start ->
        val opacity = typed.opacity(token, now)
        if (opacity < 1f) {
            addStyle(SpanStyle(color = PeeringColors.ink.copy(alpha = opacity)), start, starts.getOrElse(token + 1) { rendered.length })
        }
    }
    appendInlineContent(CURSOR)
}
