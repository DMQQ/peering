package pl.dmq.peering.feature.agents

import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.wire.AgentSessionState

/** A chat's state as a small icon: the caution hue while it waits on you, the danger hue once it failed, ink while it works. */
@Composable
internal fun ChatStateMark(state: AgentSessionState, size: Dp, modifier: Modifier = Modifier) {
    Icon(
        when (state) {
            AgentSessionState.AWAITING_APPROVAL -> AppIcons.privacy
            AgentSessionState.FAILED -> AppIcons.warning
            else -> AppIcons.sparkles
        },
        contentDescription = null,
        tint = when (state) {
            AgentSessionState.AWAITING_APPROVAL -> PeeringColors.caution
            AgentSessionState.FAILED -> PeeringColors.danger
            AgentSessionState.WORKING -> PeeringColors.ink.copy(alpha = 0.8f)
            else -> PeeringColors.muted
        },
        modifier = modifier.size(size),
    )
}
