package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.blockTouches
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** Back to the computer's desktop (the app stays open) and close, for an app or window shown on its own. */
@Composable
internal fun WindowControlBar(
    appName: String?,
    maxNameWidth: Double,
    onBack: (() -> Unit)?,
    onClose: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier.sessionSurface(PillShape).blockTouches().padding(horizontal = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        onBack?.let { Disc(SessionIcons.left, stringResource(R.string.window_bar_back), it) }
        if (!appName.isNullOrEmpty()) {
            Text(
                appName,
                style = PeeringText.footnote.copy(fontWeight = FontWeight.SemiBold),
                color = PeeringColors.ink.copy(alpha = 0.9f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.widthIn(max = maxNameWidth.dp).padding(horizontal = if (onBack == null) 8.dp else 2.dp),
            )
        }
        onClose?.let { Disc(AppIcons.close, stringResource(R.string.window_bar_close), it) }
    }
}

/** A 34 disc inside the 44 a thumb needs. */
@Composable
private fun Disc(icon: ImageVector, label: String, onClick: () -> Unit) {
    Box(Modifier.size(44.dp).tappable(onClick), contentAlignment = Alignment.Center) {
        Box(Modifier.size(34.dp).clip(PillShape).background(PeeringColors.surface), contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = label, tint = PeeringColors.ink.copy(alpha = 0.9f), modifier = Modifier.size(18.dp))
        }
    }
}
