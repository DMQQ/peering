package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.OpenWith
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
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.CompactKeyShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

private val STRIP_KEY_SIZE = 40.dp

/**
 * One key of the strip, all the same height and look: an icon and a short word, or either alone. The accent fills one that
 * is on. A plain click, so the row's scrolling cancels it and a key does not fire when the row is dragged.
 */
@Composable
internal fun StripKey(
    face: String?,
    onClick: () -> Unit,
    icon: ImageVector? = null,
    /** A key's own sign, such as the Mac's command mark, in the icon's place. */
    mark: String? = null,
    name: String = face.orEmpty(),
    on: Boolean = false,
    state: String? = null,
    suggested: Boolean = false,
) {
    val spokenState = state ?: if (suggested) stringResource(R.string.shortcuts_panel_suggested) else null
    Row(
        Modifier
            .height(STRIP_KEY_SIZE)
            .widthIn(min = STRIP_KEY_SIZE)
            .clip(CompactKeyShape)
            .background(if (on) PeeringColors.accent else PeeringColors.ink.copy(alpha = 0.1f))
            .tappable(withHaptic(onClick))
            .semantics {
                contentDescription = name
                if (spokenState != null) stateDescription = spokenState
            }
            .padding(horizontal = if (face == null) 10.dp else 14.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // The sparkle takes the icon's place: both beside a word read as two keys.
        val shownIcon = if (suggested) AppIcons.sparkles else icon
        if (shownIcon != null) Icon(shownIcon, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(18.dp))
        if (mark != null) KeyText(mark)
        if (face != null) KeyText(face)
    }
}

/** The one key for the four arrows, which come up over it. */
@Composable
internal fun ArrowsStripKey(press: (ArrowKey) -> Unit) {
    var isOpen by remember { mutableStateOf(false) }
    Box {
        StripKey(stringResource(R.string.remote_arrows), { isOpen = !isOpen }, icon = Icons.Outlined.OpenWith, on = isOpen)
        ArrowPad(isOpen, ArrowPadSide.OVER_KEY_ROW, onClose = { isOpen = false }, press)
    }
}

/** A keyboard's keys in a row that scrolls between the two that are always in reach: closing the keyboard, and Return. */
@Composable
internal fun KeyStripRow(onHide: () -> Unit, onReturn: () -> Unit, keys: @Composable RowScope.() -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.padding(start = 10.dp)) { DoneKey(onHide) }
        Row(
            Modifier.weight(1f).horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
            content = keys,
        )
        Box(Modifier.padding(end = 10.dp)) {
            StripKey(null, onReturn, icon = SessionIcons.enter, name = stringResource(R.string.key_strip_return))
        }
    }
}

@Composable
internal fun KeyStripRule() {
    Box(Modifier.width(1.dp).height(24.dp).background(PeeringColors.ink.copy(alpha = 0.2f)))
}

/** A chevron on a blue disc, unlike every key beside it: the way to close the keyboard. */
@Composable
private fun DoneKey(onClick: () -> Unit) {
    val name = stringResource(R.string.remote_keyboard_hide)
    Box(
        Modifier.size(STRIP_KEY_SIZE).clip(CircleShape).background(PeeringColors.accent).tappable(withHaptic(onClick)).semantics { contentDescription = name },
        contentAlignment = Alignment.Center,
    ) {
        Icon(SessionIcons.down, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(22.dp))
    }
}

@Composable
private fun KeyText(text: String) {
    Text(text, style = PeeringText.footnoteMedium, color = PeeringColors.ink, maxLines = 1)
}

@Composable
private fun withHaptic(onClick: () -> Unit): () -> Unit {
    val haptics = LocalHapticFeedback.current
    return {
        haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        onClick()
    }
}
