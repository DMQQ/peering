package pl.dmq.peering.feature.agents

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

/**
 * The end of a chat drawn small: its newest lines pinned to the bottom edge, as a chat follows its newest line, and
 * faded out at the top where the older ones are cut off. A still picture redrawn when the chat changes, with no scrolling of its own.
 */
@Composable
fun ChatMiniature(lines: List<MiniatureLine>, background: Color, modifier: Modifier = Modifier) {
    Box(modifier.clip(peeringShapes.small)) {
        Column(
            Modifier.fillMaxSize().padding(horizontal = 10.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.Bottom),
        ) {
            lines.forEach { MiniatureRow(it) }
        }
        Box(Modifier.fillMaxWidth().height(28.dp).background(Brush.verticalGradient(listOf(background, Color.Transparent))))
    }
}

@Composable
private fun MiniatureRow(line: MiniatureLine) {
    val style = PeeringText.caption2.copy(fontSize = 10.5.sp, lineHeight = 13.sp)
    when (line.kind) {
        MiniatureKind.USER -> Text(
            line.text,
            style = style,
            color = PeeringColors.ink.copy(alpha = 0.9f),
            maxLines = 3,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .fillMaxWidth()
                .clip(peeringShapes.extraSmall)
                .background(PeeringColors.containerHighest)
                .padding(horizontal = 7.dp, vertical = 4.dp),
        )
        MiniatureKind.REPLY -> Text(line.text, style = style, color = PeeringColors.ink.copy(alpha = 0.72f), maxLines = 6, overflow = TextOverflow.Ellipsis)
        MiniatureKind.TOOL -> Text(
            line.text,
            style = style.copy(fontFamily = FontFamily.Monospace, fontSize = 10.sp),
            color = PeeringColors.muted,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        MiniatureKind.NOTICE -> Text(line.text, style = style, color = PeeringColors.muted, maxLines = 2, overflow = TextOverflow.Ellipsis)
        MiniatureKind.FAILURE -> Text(line.text, style = style, color = PeeringColors.danger, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}
