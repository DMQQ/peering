package pl.dmq.peering.feature.remote

import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.coerceAtLeast
import androidx.compose.ui.unit.coerceAtMost
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.dock.LocalDockApps
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.RailShape
import pl.dmq.peering.ui.theme.StatusCardShape
import pl.dmq.peering.ui.theme.peeringShapes

private val CARD_WIDTH = 340.dp
private val CARD_HEIGHT = 340.dp
private val AVATAR = 46.dp

/**
 * The left column of a landscape screen: the avatar capsule that grows into the status card, and the running apps under it.
 * The open card covers the apps and stays until closed.
 */
@Composable
internal fun LandscapeStatus(
    ui: StatusUi,
    actions: StatusActions,
    expanded: Boolean,
    onTap: () -> Unit,
    aside: Boolean,
    modifier: Modifier = Modifier,
) {
    if (expanded) DisposableEffect(Unit) {
        actions.onHoldingScreenScale(true)
        onDispose { actions.onHoldingScreenScale(false) }
    }
    val shift by animateDpAsState(if (aside) (-174).dp else 0.dp, label = "column aside")
    BoxWithConstraints(modifier.fillMaxSize().padding(ChromeMetrics.edgeInset)) {
        var capsuleHeight by remember { mutableStateOf(CAPSULE_ESTIMATE) }
        val room = maxHeight
        Column(Modifier.offset(x = shift), verticalArrangement = Arrangement.spacedBy(ChromeMetrics.panelGap)) {
            CompositionLocalProvider(LocalRailMetrics provides RailMetrics.roomy) {
                Capsule(ui, actions, onTap, Modifier.measuredHeight { capsuleHeight = it })
                val twoIcons = AVATAR * 2 + 10.dp
                LocalDockApps.current?.let { AppTray(it, (room - capsuleHeight - ChromeMetrics.panelGap).coerceAtLeast(twoIcons)) }
            }
        }
        if (expanded) {
            Box(
                Modifier.width(CARD_WIDTH).heightIn(min = CARD_HEIGHT.coerceAtMost(room), max = room)
                    .sessionSurface(StatusCardShape).animateContentSize(Motion.spring()).verticalScroll(rememberScrollState()),
            ) { StatusCard(ui, actions, onTap) }
        }
    }
}

private val CAPSULE_ESTIMATE = 200.dp

@Composable
private fun Capsule(ui: StatusUi, actions: StatusActions, onOpen: () -> Unit, modifier: Modifier) {
    Column(
        modifier.width(ChromeMetrics.panelWidth).sessionSurface(RailShape).padding(ChromeMetrics.railPadding),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Box(Modifier.tappable(onOpen)) { ComputerAvatar(ui.wallpaper, ui.overlay, AVATAR, shape = peeringShapes.medium) }
        LockRailButton(ui, actions)
        if (ui.canReturnToMosaic) RailButton(
            AppIcons.grid,
            stringResource(R.string.session_mosaic),
            actions.onBackToMosaic,
            description = stringResource(R.string.session_back_to_mosaic),
        )
        if (ui.mosaicWindows != null) RailButton(
            AppIcons.close,
            stringResource(R.string.session_close),
            actions.onCloseMosaic,
            description = stringResource(R.string.session_close_mosaic),
        )
        if (ui.terminalOffered) {
            RailButton(
                SessionIcons.terminal,
                stringResource(R.string.remote_chip_terminal),
                actions.onOpenTerminal,
                description = stringResource(R.string.remote_terminal_description),
            )
        }
    }
}
