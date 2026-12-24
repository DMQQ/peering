package pl.dmq.peering.feature.connect

import androidx.compose.foundation.layout.Box
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.TourLayer
import pl.dmq.peering.ui.kit.rememberConnectTourAnchors
import pl.dmq.peering.ui.kit.connectTourAnchor
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

// The tab is rebuilt on return from a session, and the arrival is for opening the app.
private var entrancePlayed = false

/** The Connect layout: header, what went wrong, the first pairing note, the computers, and the switch that protects them. */
@Composable
internal fun ConnectScreen(
    state: ConnectUiState,
    actions: ConnectActions,
    home: ConnectHome,
    protection: AppProtection,
    modifier: Modifier = Modifier,
    bottomClearance: Dp = 36.dp,
) {
    var renamingId by rememberSaveable { mutableStateOf<String?>(null) }
    val anchors = rememberConnectTourAnchors()
    Column(
        modifier = modifier
            .fillMaxSize()
            .entrance()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 18.dp)
            .padding(bottom = bottomClearance),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        ConnectHeader(home.onAddMac)
        Notices(state, actions, home)
        if (state.loaded && state.listing.paired.isEmpty()) {
            Box(Modifier.connectTourAnchor(anchors, ConnectTourTarget.FirstPairing)) { FirstConnectionCard() }
        }
        Box(Modifier.connectTourAnchor(anchors, ConnectTourTarget.Macs)) {
            MacListSection(state, actions, home, onRename = { renamingId = it.id })
        }
        ProtectionCard(protection)
    }
    if (home.tourDue && state.loaded) TourLayer(connectTourSteps(), anchors, home.onTourSeen)
    state.listing.paired.firstOrNull { it.id == renamingId }?.let { row ->
        RenameDialog(
            current = row.name.orEmpty(),
            onSave = {
                actions.onRename(row.id, it)
                renamingId = null
            },
            onDismiss = { renamingId = null },
        )
    }
}

@Composable
private fun Notices(state: ConnectUiState, actions: ConnectActions, home: ConnectHome) {
    val notices = buildList<@Composable () -> Unit> {
        home.failure?.let { failure ->
            add { FailureCard(failure, home.failureText.orEmpty(), home, onSearchNearby = actions.onSearchAgain) }
        }
        if (home.pairingsUnreadable) {
            add {
                NoticeCard(
                    stringResource(R.string.connect_pairings_unreadable),
                    home.onDismissUnreadable,
                    title = stringResource(R.string.failure_pairings_title),
                )
            }
        }
        state.message?.let { message ->
            add { NoticeCard(message.text(), actions.onDismissMessage, isFailure = message.isFailure) }
        }
    }
    NoticePager(notices)
}

@Composable
private fun Modifier.entrance(): Modifier {
    var visible by remember { mutableStateOf(entrancePlayed) }
    LaunchedEffect(Unit) {
        if (!entrancePlayed) {
            entrancePlayed = true
            delay(50)
        }
        visible = true
    }
    val alpha by animateFloatAsState(if (visible) 1f else 0f, tween(300), label = "entrance")
    return graphicsLayer { this.alpha = alpha }
}
