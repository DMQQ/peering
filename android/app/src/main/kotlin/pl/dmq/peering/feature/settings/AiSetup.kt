package pl.dmq.peering.feature.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** One line for the person's own AI assistant; the steps live in the file it names (AISetup.swift). */
private const val PROMPT = "Set up Peering on my Mac and phone. Read https://getpeering.app/ai-setup.txt and follow it with me, " +
    "step by step. Ask before you download or change anything, and tell me when I need to click something myself."

private const val COPIED_SHOWN_MS = 1_600L

/** Copies the prompt; the first value is true for a moment afterwards. */
@Composable
internal fun rememberAiSetupCopy(): Pair<Boolean, () -> Unit> {
    val clipboard = LocalClipboardManager.current
    var copied by remember { mutableStateOf(false) }
    LaunchedEffect(copied) {
        if (copied) {
            delay(COPIED_SHOWN_MS)
            copied = false
        }
    }
    return copied to {
        clipboard.setText(AnnotatedString(PROMPT))
        copied = true
    }
}

/** For the person who would rather have an assistant do the computer half. */
@Composable
fun AiSetupLink(modifier: Modifier = Modifier) {
    val (copied, copy) = rememberAiSetupCopy()
    Row(
        modifier.fillMaxWidth().heightIn(min = 44.dp).tappable(copy),
        horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(if (copied) AppIcons.check else AppIcons.sparkles, null, tint = PeeringColors.accent, modifier = Modifier.size(14.dp))
        Text(
            stringResource(if (copied) R.string.settings_more_copied else R.string.settings_ai_setup),
            style = PeeringText.footnoteMedium,
            color = PeeringColors.accent,
        )
    }
}
