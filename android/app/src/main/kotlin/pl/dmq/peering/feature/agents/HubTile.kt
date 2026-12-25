package pl.dmq.peering.feature.agents

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.kit.WidthClass
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.HubTileShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** Taller on a tablet or an unfolded phone, as the iPhone's tiles are on a roomy screen. */
@Composable
internal fun hubTileHeight(): Dp = if (LocalConfiguration.current.smallestScreenWidthDp >= WidthClass.MEDIUM_FROM_DP) 320.dp else 230.dp

/** One card of the Agents page: a small picture of the session above a footer with its name. */
@Composable
internal fun HubTile(
    title: String,
    modifier: Modifier = Modifier,
    faceModifier: Modifier = Modifier,
    waitsOnYou: Boolean = false,
    faceHeight: Dp = hubTileHeight(),
    mark: @Composable () -> Unit,
    face: @Composable BoxScope.() -> Unit,
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(
            Modifier.fillMaxWidth().height(faceHeight).clip(HubTileShape)
                .background(if (waitsOnYou) PeeringColors.accent.copy(alpha = 0.22f) else PeeringColors.ink.copy(alpha = 0.07f))
                .then(faceModifier),
            content = face,
        )
        Row(Modifier.padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Box(Modifier.size(18.dp), contentAlignment = Alignment.Center) { mark() }
            Text(
                title,
                style = PeeringText.captionSemibold.copy(fontSize = 12.sp),
                color = PeeringColors.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            if (waitsOnYou) {
                Icon(AgentIcons.hand, contentDescription = stringResource(R.string.hub_waiting_on_you), tint = PeeringColors.accent, modifier = Modifier.size(12.dp))
            }
        }
    }
}
