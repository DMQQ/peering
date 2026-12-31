package pl.dmq.peering.feature.remote.dock

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.ApplicationIcon
import pl.dmq.peering.session.screen.dock.AppActionKind
import pl.dmq.peering.ui.kit.blockTouches
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.theme.peeringShapes
import pl.dmq.peering.wire.CaptureSourceDescriptor

internal val WindowsCardWidth = 300.dp

/** An app's windows to pick from and what can be done to it. */
@Composable
internal fun WindowsCard(
    apps: DockApps,
    app: DockApp,
    card: DockCardState,
    onShow: (CaptureSourceDescriptor) -> Unit,
    onPick: (AppActionKind) -> Unit,
) {
    val windows = apps.windows(app)
    Column(
        Modifier.width(WindowsCardWidth).sessionSurface(peeringShapes.large).blockTouches().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            ApplicationIcon(app.iconData, 28.dp)
            Text(app.title, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (windows.isEmpty()) {
            Text(stringResource(R.string.dock_no_windows), style = PeeringText.caption, color = PeeringColors.muted)
        } else {
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                windows.forEach { window -> WindowTile(window, app) { onShow(window) } }
            }
        }
        ActionRows(apps.cardActions(app), card, onPick)
    }
}

@Composable
private fun WindowTile(window: CaptureSourceDescriptor, app: DockApp, onClick: () -> Unit) {
    Column(Modifier.width(128.dp).tappable(onClick), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(
            Modifier.size(128.dp, 80.dp).clip(peeringShapes.small).background(PeeringColors.ink.copy(alpha = 0.07f)),
            contentAlignment = Alignment.Center,
        ) {
            val preview = window.thumbnail?.jpegData
            if (preview != null) WindowPicture(preview) else ApplicationIcon(app.iconData, 36.dp)
        }
        Text(window.title, style = PeeringText.caption, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun WindowPicture(jpeg: ByteArray) {
    val image = remember(jpeg) { BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size)?.asImageBitmap() } ?: return
    Image(image, contentDescription = null, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Fit)
}

@Composable
private fun ActionRows(actions: List<AppActionKind>, card: DockCardState, onPick: (AppActionKind) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        actions.forEachIndexed { index, action ->
            if (action.isDestructive && (index == 0 || !actions[index - 1].isDestructive)) HorizontalDivider(color = PeeringColors.ink.copy(alpha = 0.14f))
            Box(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 40.dp)
                    .onGloballyPositioned { card.offer(action, it.boundsInRoot()) }
                    .clip(PillShape)
                    .background(PeeringColors.ink.copy(alpha = if (card.hovered == action) 0.12f else 0f))
                    .tappable({ onPick(action) })
                    .padding(horizontal = 14.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                Text(
                    stringResource(action.label()),
                    style = PeeringText.subheadline,
                    color = if (action.isDestructive) PeeringColors.danger else PeeringColors.ink,
                )
            }
        }
    }
}
