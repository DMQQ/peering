package pl.dmq.peering.feature.agents

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.session.agent.AgentCitation
import pl.dmq.peering.session.agent.AgentMentions
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.theme.ControlTileShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

private val bubbleShape = ControlTileShape

/** What you said: the files it mentioned, the passage it quoted, and the words in the one blue bubble. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun UserMessage(text: String, onAskAgain: (() -> Unit)?, onCite: ((String) -> Unit)?) {
    val clipboard = LocalClipboardManager.current
    var menuOpen by remember { mutableStateOf(false) }
    val (files, rest) = remember(text) { AgentMentions.split(text) }
    val parts = remember(text) { AgentCitation.split(if (files.isEmpty()) text else rest) }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
        Box(Modifier.padding(start = 40.dp)) {
            Column(
                Modifier.combinedClickable(onClick = { menuOpen = true }, onLongClick = { menuOpen = true }),
                horizontalAlignment = Alignment.End,
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                files.forEach { SentFile(it.substringAfterLast('/')) }
                parts.quote?.let { QuoteCard(it) }
                if (parts.body.isNotEmpty() || (files.isEmpty() && parts.quote == null)) {
                    Text(
                        parts.body,
                        style = PeeringText.body.copy(fontSize = 16.sp),
                        color = PeeringColors.ink,
                        modifier = Modifier.clip(bubbleShape).background(PeeringColors.accent).padding(horizontal = 12.dp, vertical = 9.dp),
                    )
                }
            }
            PeeringMenu(menuOpen, { menuOpen = false }) {
                val close = { menuOpen = false }
                PeeringMenuItem(stringResource(R.string.agents_copy), icon = AppIcons.copy, onClick = {
                    close()
                    clipboard.setText(AnnotatedString(text))
                })
                if (onCite != null) {
                    PeeringMenuItem(stringResource(R.string.agents_cite), icon = AgentIcons.quote, onClick = {
                        close()
                        onCite(text)
                    })
                }
                if (onAskAgain != null) {
                    PeeringMenuItem(stringResource(R.string.agents_ask_again), icon = AgentIcons.replay, onClick = {
                        close()
                        onAskAgain()
                    })
                }
            }
        }
    }
}

@Composable
private fun SentFile(name: String) {
    Row(
        Modifier.clip(bubbleShape).background(PeeringColors.ink.copy(alpha = 0.07f)).padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Icon(fileGlyph(name), contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(16.dp))
        Text(middleTruncated(name, 32), style = PeeringText.footnoteMedium.copy(fontSize = 12.5.sp), color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

private fun fileGlyph(name: String): ImageVector = when (name.substringAfterLast('.', "").lowercase()) {
    "png", "jpg", "jpeg", "gif", "heic", "webp", "bmp", "tiff", "svg" -> AppIcons.image
    "swift", "kt", "java", "c", "h", "cpp", "m", "py", "js", "ts", "tsx", "jsx", "go", "rs", "rb", "sh", "css", "html" -> AppIcons.code
    "zip", "gz", "tar", "7z", "rar", "bz2", "xz" -> AgentIcons.archive
    else -> AppIcons.document
}
