package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.CompactKeyShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

private val STRIP_KEY_SIZE = 40.dp

/**
 * One key of the strip: all the same height and look, a word or a glyph on a faint fill, the accent when it is on. A
 * plain click, so the row's scrolling cancels it and a key does not fire when the row is dragged.
 */
@Composable
internal fun StripKey(
    name: String,
    onClick: () -> Unit,
    icon: ImageVector? = null,
    face: String? = null,
    on: Boolean = false,
    state: String? = null,
    suggested: Boolean = false,
) {
    val spokenState = state ?: if (suggested) stringResource(R.string.shortcuts_panel_suggested) else null
    Box(
        Modifier
            .heightIn(min = STRIP_KEY_SIZE, max = STRIP_KEY_SIZE)
            .widthIn(min = STRIP_KEY_SIZE)
            .clip(CompactKeyShape)
            .background(if (on) PeeringColors.accent else PeeringColors.ink.copy(alpha = 0.1f))
            .tappable(withHaptic(onClick))
            .semantics {
                contentDescription = name
                if (spokenState != null) stateDescription = spokenState
            }
            .padding(horizontal = 12.dp),
        contentAlignment = Alignment.Center,
    ) {
        if (face != null) {
            KeyFace(face, suggested)
        } else if (icon != null) {
            Icon(icon, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(20.dp))
        }
    }
}

@Composable
private fun KeyFace(face: String, suggested: Boolean) {
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        if (suggested) Icon(AppIcons.sparkles, contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.7f), modifier = Modifier.size(12.dp))
        KeyText(face)
    }
}

/** The accent capsule that closes the keyboard. */
@Composable
internal fun DoneKey(onClick: () -> Unit) {
    val name = stringResource(R.string.remote_keyboard_hide)
    Row(
        Modifier
            .height(STRIP_KEY_SIZE)
            .clip(CircleShape)
            .background(PeeringColors.accent)
            .tappable(withHaptic(onClick))
            .semantics { contentDescription = name }
            .padding(horizontal = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(SessionIcons.down, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(18.dp))
        KeyText(stringResource(R.string.key_strip_done))
    }
}

@Composable
private fun KeyText(text: String) {
    Text(text, style = PeeringText.subheadline.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), color = PeeringColors.ink, maxLines = 1)
}

@Composable
private fun withHaptic(onClick: () -> Unit): () -> Unit {
    val haptics = LocalHapticFeedback.current
    return {
        haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        onClick()
    }
}
