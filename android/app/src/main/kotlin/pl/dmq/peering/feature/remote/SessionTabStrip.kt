package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.max
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringAlert
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

private val MINIMUM_TAB = 116.dp
private val TAB_HEIGHT = 32.dp

/** The computers that are open, one tab each, and the plus that opens another. */
@Composable
internal fun SessionTabStrip(ui: SessionTabsUi, modifier: Modifier = Modifier) {
    var ending by remember { mutableStateOf<SessionTabUi?>(null) }
    Row(
        modifier.padding(horizontal = 8.dp).sessionSurface(peeringShapes.medium).padding(4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BoxWithConstraints(Modifier.weight(1f)) {
            val width = max(MINIMUM_TAB, maxWidth / ui.tabs.size)
            Row(Modifier.horizontalScroll(rememberScrollState())) {
                ui.tabs.forEach { tab -> Tab(tab, Modifier.width(width)) { ending = tab } }
            }
        }
        if (ui.others.isNotEmpty()) AddButton(ui.others)
    }
    ending?.let { tab ->
        PeeringAlert(
            title = stringResource(R.string.session_end_named_title, tab.name),
            message = stringResource(R.string.session_end_tab_message),
            confirm = stringResource(R.string.session_end),
            onConfirm = {
                ending = null
                tab.onClose()
            },
            cancel = stringResource(R.string.session_keep_it),
            onCancel = { ending = null },
            destructive = true,
        )
    }
}

@Composable
private fun Tab(tab: SessionTabUi, modifier: Modifier, onAskEnd: () -> Unit) {
    val fill = if (tab.isShown) PeeringColors.ink.copy(alpha = 0.17f) else Color.Transparent
    Row(
        modifier.height(TAB_HEIGHT).background(fill, peeringShapes.small).tappable(tab.onSelect),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(26.dp, TAB_HEIGHT), contentAlignment = Alignment.Center) {
            if (tab.isShown) {
                Box(Modifier.size(26.dp, TAB_HEIGHT).tappable(onAskEnd), contentAlignment = Alignment.Center) {
                    Icon(AppIcons.close, stringResource(R.string.session_end_named, tab.name), tint = PeeringColors.muted, modifier = Modifier.size(12.dp))
                }
            }
        }
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            Dot(tab.dot)
            Text(
                tab.name,
                style = PeeringText.captionSemibold,
                color = if (tab.isShown) PeeringColors.ink else PeeringColors.muted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(start = 6.dp),
            )
        }
        Box(Modifier.width(26.dp))
    }
}

@Composable
private fun Dot(dot: TabDot) {
    val base = Modifier.size(6.dp)
    Box(
        when (dot) {
            TabDot.READY -> base.background(PeeringColors.accent, CircleShape)
            TabDot.RECONNECTING -> base.background(PeeringColors.caution, CircleShape)
            TabDot.UNKNOWN -> base.border(1.dp, PeeringColors.ink.copy(alpha = 0.35f), CircleShape)
        },
    )
}

@Composable
private fun AddButton(others: List<ClosedComputer>) {
    var open by remember { mutableStateOf(false) }
    Box {
        Box(Modifier.padding(start = 6.dp).size(TAB_HEIGHT).tappable({ open = true }), contentAlignment = Alignment.Center) {
            Icon(Icons.Outlined.Add, stringResource(R.string.session_another_computer), tint = PeeringColors.ink, modifier = Modifier.size(16.dp))
        }
        PeeringMenu(expanded = open, onDismiss = { open = false }) {
            others.forEach { computer ->
                PeeringMenuItem(title = computer.name, onClick = {
                    open = false
                    computer.onOpen()
                })
            }
        }
    }
}
