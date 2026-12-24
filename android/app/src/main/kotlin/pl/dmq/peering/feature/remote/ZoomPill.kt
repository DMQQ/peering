package pl.dmq.peering.feature.remote

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Refresh
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import java.text.NumberFormat
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.ZoomPillRules
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** How far the picture is zoomed; a tap puts it back. [top] is in dp of [modifier]'s box. */
@Composable
internal fun ZoomPill(shown: Boolean, zoom: Double, top: Double, onReset: () -> Unit, modifier: Modifier = Modifier) {
    val percent = NumberFormat.getPercentInstance().format(zoom)
    val label = stringResource(R.string.picture_reset_zoom)
    Box(modifier.fillMaxSize()) {
        AnimatedVisibility(
            shown,
            modifier = Modifier.align(Alignment.TopCenter).offset(y = top.dp),
            enter = scaleIn(initialScale = 0.85f) + fadeIn(),
            exit = scaleOut(targetScale = 0.85f) + fadeOut(),
        ) {
            Box(
                Modifier.height(ZoomPillRules.TOUCH_HEIGHT.dp).tappable(onReset).semantics {
                    contentDescription = label
                    stateDescription = percent
                },
                contentAlignment = Alignment.Center,
            ) {
                Row(
                    Modifier.height(34.dp).sessionSurface(PillShape).padding(horizontal = 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Icon(Icons.Outlined.Refresh, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(15.dp))
                    Text(percent, style = PeeringText.footnote.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"), color = PeeringColors.ink)
                }
            }
        }
    }
}
