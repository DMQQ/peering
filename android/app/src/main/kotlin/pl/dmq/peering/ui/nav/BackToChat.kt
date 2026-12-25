package pl.dmq.peering.ui.nav

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.sessionmode.SessionMode
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.ChatVisit
import pl.dmq.peering.ui.wiring.HubRequest

/** Leaves for the screen when a chat in the hub asked to watch it. */
@Composable
internal fun WatchFromChat(active: ActiveSession, modes: SessionModes) {
    val chatId = active.watchRequest
    LaunchedEffect(chatId) {
        if (chatId == null) return@LaunchedEffect
        active.watchRequest = null
        active.watching = ChatVisit(chatId, modes.mode ?: SessionMode.SCREEN)
        modes.visit(SessionMode.SCREEN)
    }
}

/** Floats over the picture while watching from a chat, the one way back to it. */
@Composable
internal fun BoxScope.BackToChat(active: ActiveSession, modes: SessionModes, openHub: () -> Unit) {
    val visit = active.watching
    AnimatedVisibility(
        visible = visit != null,
        modifier = Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 88.dp),
        enter = slideInVertically { -it } + fadeIn(),
        exit = slideOutVertically { -it } + fadeOut(),
    ) {
        Row(
            Modifier.height(38.dp).clip(PillShape).background(PeeringColors.containerHigh)
                .border(1.dp, PeeringColors.ink.copy(alpha = 0.16f), PillShape)
                .tappable(onClick = { if (visit != null) returnToChat(active, modes, visit, openHub) })
                .padding(horizontal = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(16.dp))
            Text(stringResource(R.string.followup_back_to_chat), style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
        }
    }
}

private fun returnToChat(active: ActiveSession, modes: SessionModes, visit: ChatVisit, openHub: () -> Unit) {
    active.watching = null
    active.controller.agentChat?.select(visit.chatId)
    active.hubRequest = HubRequest.CHAT
    if (visit.previousMode != SessionMode.SCREEN) modes.visit(visit.previousMode)
    // The workspace mode is the hub, so visiting it has already opened it.
    if (visit.previousMode != SessionMode.WORKSPACE) openHub()
}
