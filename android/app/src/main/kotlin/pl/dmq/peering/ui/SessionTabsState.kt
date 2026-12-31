package pl.dmq.peering.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.ClosedComputer
import pl.dmq.peering.feature.remote.SessionTabUi
import pl.dmq.peering.feature.remote.SessionTabsUi
import pl.dmq.peering.feature.remote.TabDot
import pl.dmq.peering.session.controller.SessionPhase

@Composable
internal fun rememberSessionTabs(wiring: FeatureWiring): SessionTabsUi {
    val open by wiring.holder.open.collectAsState()
    val shown by wiring.holder.active.collectAsState()
    val trusted by remember(wiring) { wiring.trusted.trustedHosts() }.collectAsState(emptyList())
    val unnamed = stringResource(R.string.session_computer)
    val tabs = open.map { session ->
        key(session) {
            val state by session.controller.state.collectAsState()
            val phase = state.phase
            SessionTabUi(
                name = session.target.hostId?.let(wiring::displayName) ?: (phase as? SessionPhase.Ready)?.hostName ?: unnamed,
                dot = when (phase) {
                    is SessionPhase.Ready -> TabDot.READY
                    is SessionPhase.Reconnecting -> TabDot.RECONNECTING
                    else -> TabDot.UNKNOWN
                },
                isShown = session === shown,
                onSelect = { wiring.holder.activate(session) },
                onClose = { wiring.holder.close(session) },
            )
        }
    }
    val openIds = open.mapNotNull { it.target.hostId }.toSet()
    val others = trusted.filterNot { it.id in openIds }
        .map { host -> ClosedComputer(wiring.displayName(host.id) ?: host.name ?: unnamed) { wiring.connectOrResume(host.id, mayWait = false) } }
    return SessionTabsUi(tabs, others)
}
