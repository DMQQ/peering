package pl.dmq.peering.feature.connect

import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.LaptopMac
import androidx.compose.material.icons.outlined.Refresh
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.wire.PROTOCOL_VERSION
import pl.dmq.peering.session.hosts.HostWaiting
import pl.dmq.peering.session.hosts.MacList
import pl.dmq.peering.ui.kit.cardBackground
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.pressable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

private const val SPIN_MS = 1_200L

/** "Your Macs": paired and nearby computers in one list, the readiest first. */
@Composable
internal fun MacListSection(state: ConnectUiState, actions: ConnectActions, home: ConnectHome, onRename: (HostRow) -> Unit) {
    val paired = state.listing.paired.associateBy { it.id }
    val nearby = state.listing.nearby.associateBy { it.id }
    val entries = MacList.ordered(
        paired = state.listing.paired.map { it.id },
        nearby = state.listing.nearby.map { it.id },
        active = paired.values.firstOrNull { it.status == HostStatus.Connected }?.id,
        reachable = paired.values.filter { it.status != HostStatus.Unknown }.map { it.id }.toSet(),
    )
    Column(Modifier.fillMaxWidth().animateContentSize(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        ListHeader(searching = entries.none { it.hostId in nearby }, onSearchAgain = actions.onSearchAgain)
        entries.forEach { entry ->
            key(entry.hostId) {
                Arriving {
                    if (entry.isPaired) {
                        paired[entry.hostId]?.let { PairedCard(it, state, actions, home, onRename) }
                    } else {
                        nearby[entry.hostId]?.let { NearbyCard(it, state, actions) }
                    }
                }
            }
        }
        BrowseStatus(state, empty = entries.isEmpty(), onOpenWifiSettings = actions.onOpenWifiSettings)
    }
}

/** A fade and eight points of rise, so a new computer reads as a name appearing rather than a list being rearranged. */
@Composable
private fun Arriving(content: @Composable () -> Unit) {
    val progress = remember { Animatable(0f) }
    LaunchedEffect(Unit) { progress.animateTo(1f, tween(300)) }
    Box(
        Modifier.animatesPlacement().graphicsLayer {
            alpha = progress.value
            translationY = (1f - progress.value) * 8.dp.toPx()
        },
    ) { content() }
}

@Composable
private fun ListHeader(searching: Boolean, onSearchAgain: () -> Unit) {
    var spinning by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val busy = spinning || searching
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(Icons.Outlined.LaptopMac, null, tint = PeeringColors.muted, modifier = Modifier.size(16.dp))
        Text(stringResource(R.string.mac_your_macs), style = PeeringText.footnoteMedium, color = PeeringColors.muted, modifier = Modifier.weight(1f))
        val label = stringResource(R.string.mac_search_again)
        Box(
            Modifier
                .size(28.dp)
                .semantics { contentDescription = label }
                .pressable(
                    onClick = {
                        onSearchAgain()
                        spinning = true
                        scope.launch {
                            delay(SPIN_MS)
                            spinning = false
                        }
                    },
                    enabled = !busy,
                )
                .clip(CircleShape)
                .background(PeeringColors.surface),
            contentAlignment = Alignment.Center,
        ) {
            if (busy) {
                PeeringSpinner(size = 14.dp, color = PeeringColors.muted)
            } else {
                Icon(Icons.Outlined.Refresh, null, tint = PeeringColors.muted, modifier = Modifier.size(14.dp))
            }
        }
    }
}

@Composable
private fun PairedCard(row: HostRow, state: ConnectUiState, actions: ConnectActions, home: ConnectHome, onRename: (HostRow) -> Unit) {
    val resources = LocalContext.current.resources
    val facts = home.facts(row.id)
    val name = row.name ?: row.id
    val detail = MacDetail.of(
        row,
        sharesName = state.listing.paired.any { it.id != row.id && (it.name ?: it.id) == name },
        facts = facts,
        relayRegistered = state.relay.hosts[row.id],
        relayReachable = state.relay.reachable,
    )
    val wait = home.wait?.takeIf { it.hostId == row.id }?.status
    val open = row.status == HostStatus.Connected
    val busy = state.isBusy && !open
    var choosingPicture by rememberSaveable { mutableStateOf(false) }
    if (choosingPicture) {
        ComputerPictureSheet(row.id, onPick = { home.onPickPicture(row.id, it) }, onDismiss = { choosingPicture = false })
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box {
            MacCard(
                hostId = row.id,
                name = name,
                detail = when (wait) {
                    HostWaiting.Status.LOOKING -> stringResource(R.string.mac_looking)
                    HostWaiting.Status.NOT_FOUND -> stringResource(R.string.mac_not_found)
                    null -> detail.text(resources)
                },
                isLookedFor = wait == HostWaiting.Status.LOOKING,
                presence = when (row.status) {
                    HostStatus.Connected -> MacPresence.Connected
                    HostStatus.Online -> MacPresence.Online
                    HostStatus.Unknown -> MacPresence.Offline
                },
                footerHeight = SHORTCUTS_HEIGHT,
                modifier = Modifier.pressable(onClick = { actions.onConnect(row.id) }, enabled = !busy),
            )
            MacMenu(
                row,
                facts = { home.facts(row.id) },
                busy = state.isBusy,
                actions = MacMenuActions(
                    hasSavedPassword = { home.hasSavedPassword(row.id) },
                    onConnectVia = { actions.onConnectVia(row.id, it) },
                    onWake = { actions.onWake(row.id) },
                    onRename = { onRename(row) },
                    onChoosePicture = { choosingPicture = true },
                    onForgetPassword = { home.onForgetPassword(row.id) },
                    onForget = { actions.onForget(row.id) },
                ),
                modifier = Modifier.align(Alignment.TopEnd).padding(16.dp),
            )
            MacShortcuts(
                resume = home.resume?.takeIf { it.hostId == row.id },
                enabled = !busy,
                onOpen = { home.onOpenTool(row.id, it) },
                onResume = home.onResume,
                modifier = Modifier.align(Alignment.BottomCenter),
            )
        }
        if (wait != null) {
            MacWaitNote(wait, relayIsOff = !facts.allowsRelay, onStop = home.onStopWaiting, onLookAgain = { actions.onConnect(row.id) })
        }
    }
}

@Composable
private fun NearbyCard(row: HostRow, state: ConnectUiState, actions: ConnectActions) {
    val compatible = row.protocolVersion == null || row.protocolVersion == PROTOCOL_VERSION
    MacCard(
        hostId = row.id,
        name = row.name ?: row.id,
        detail = stringResource(R.string.mac_nearby_pair),
        presence = MacPresence.Online,
        tag = if (compatible) null else stringResource(R.string.mac_update),
        modifier = Modifier.pressable(onClick = { actions.onPair(row.id) }, enabled = compatible && !state.isBusy),
    )
}

@Composable
private fun BrowseStatus(state: ConnectUiState, empty: Boolean, onOpenWifiSettings: () -> Unit) {
    if (state.nearbyPhase == NearbyPhase.NoNetwork) {
        WifiNotice(onOpenWifiSettings)
        return
    }
    val found = state.listing.nearby.size
    val status = when {
        found > 0 -> pluralStringResource(R.plurals.connect_macs_found, found, found)
        state.nearbyPhase == NearbyPhase.NoneFound -> stringResource(R.string.connect_none_found)
        else -> stringResource(R.string.connect_searching)
    }
    if (!empty) {
        Text(status, style = PeeringText.caption, color = PeeringColors.muted)
        return
    }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.size(36.dp).border(0.5.dp, PeeringColors.ink.copy(alpha = 0.12f), CircleShape), contentAlignment = Alignment.Center) {
            Icon(Icons.Outlined.LaptopMac, null, tint = PeeringColors.tertiary, modifier = Modifier.size(16.dp))
        }
        Text(status, style = PeeringText.footnote, color = PeeringColors.muted)
    }
}

@Composable
private fun WifiNotice(onOpenWifiSettings: () -> Unit) {
    Column(Modifier.fillMaxWidth().cardBackground().padding(14.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(stringResource(R.string.connect_no_network_title), style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
        Text(stringResource(R.string.connect_no_network_body), style = PeeringText.caption, color = PeeringColors.muted)
        PrimaryButton(onClick = onOpenWifiSettings, modifier = Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.connect_open_wifi_settings))
        }
    }
}
