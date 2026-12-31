package pl.dmq.peering.ui

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withTimeoutOrNull
import pl.dmq.peering.feature.connect.ConnectHome
import pl.dmq.peering.feature.connect.MacFacts
import pl.dmq.peering.feature.connect.MacTool
import pl.dmq.peering.feature.connect.RouteOffers
import pl.dmq.peering.feature.remote.HubTab
import pl.dmq.peering.feature.remote.HubTabsPresenter
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.history.LastActivity
import pl.dmq.peering.ui.nav.HubActivity
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.PreferencesKeyValueStore
import pl.dmq.peering.ui.wiring.messageRes
import pl.dmq.peering.ui.wiring.preferenceWrites
import androidx.compose.ui.res.stringResource

/** A card's shortcut waiting for its session; [resume] names the chat or shell to go back to. */
internal data class PendingTool(val hostId: String, val tool: MacTool, val resume: LastActivity? = null)

/** What the home screen asks of the app. */
@Composable
internal fun rememberConnectHome(wiring: FeatureWiring, flow: ConnectFlow): ConnectHome {
    val failure by wiring.holder.failure.collectAsState()
    val records by wiring.sessionRecords.records.collectAsState()
    val wait by wiring.waiting.wait.collectAsState()
    fun open(hostId: String, tool: MacTool, resume: LastActivity?) {
        if (!wiring.connectOrResume(hostId)) return
        if (wiring.holder.active.value?.target?.hostId != hostId) return
        wiring.pendingTool = PendingTool(hostId, tool, resume)
        flow.showingSession = true
    }
    return ConnectHome(
        facts = { hostId ->
            val used = records.filter { it.hostId == hostId }.maxOfOrNull { it.startedAt }
            wiring.facts(hostId, used)
        },
        hasSavedPassword = wiring.macPasswords::hasPassword,
        failure = failure,
        failureText = failure?.let { stringResource(it.failure.messageRes()) },
        resume = wiring.lastActivity.toResume(System.currentTimeMillis() / 1000, wiring.pins.hostIds()),
        onAcknowledgeFailure = wiring.holder::acknowledgeFailure,
        onTakeOver = { if (wiring.takeOver() != null) flow.showingSession = true },
        onOpenTool = { hostId, tool -> open(hostId, tool, null) },
        onResume = { open(it.hostId, if (it.kind == LastActivity.Kind.Chat) MacTool.Agents else MacTool.Terminals, it) },
        onForgetPassword = { wiring.macPasswords.forget(it) },
        onAddMac = { flow.addingMac = true },
        pairingsUnreadable = wiring.storage.pairingsNotice,
        onDismissUnreadable = wiring.storage::dismissPairingsNotice,
        onResetPairings = wiring.storage::resetPairings.takeIf { wiring.storage.pairingsDamaged },
        identityMissing = wiring.storage.identityMissing,
        tourDue = wiring.tips.connectDue,
        onTourSeen = wiring.tips::connectSeen,
        wait = wait,
        onStopWaiting = wiring.waiting::stop,
        onPickPicture = wiring.hostPictures::pick,
    )
}

private fun FeatureWiring.facts(hostId: String, lastUsedMillis: Long?): MacFacts {
    val phone = phoneNetwork.current()
    val allowsRelay = devicePrefs.prefs.value.allowsRelay
    val seen = discovery.addressOf(hostId) ?: lanAddresses.addressOf(hostId)
    val hotspot = phone.hotspotAddress(hotspotAddresses.addressOf(hostId) ?: seen)
    return MacFacts(
        offers = RouteOffers(
            lan = (phone.onLocalNetwork && seen != null) || hotspot != null,
            relay = allowsRelay,
            tailscale = phone.onTailnet && tailnetAddresses.addressOf(hostId) != null,
        ),
        lastUsedMillis = lastUsedMillis,
        allowsRelay = allowsRelay,
    )
}

/** Opens the tool a card asked for once [current] is ready, on the chat or shell it named. */
@Composable
internal fun OpenPendingTool(wiring: FeatureWiring, current: ActiveSession) {
    val context = LocalContext.current
    val pending = wiring.pendingTool
    LaunchedEffect(current, pending) {
        if (pending == null) return@LaunchedEffect
        if (pending.hostId != current.target.hostId) {
            wiring.pendingTool = null
            return@LaunchedEffect
        }
        current.controller.state.map { it.phase }.first { it is SessionPhase.Ready }
        select(current, pending.resume)
        val store = PreferencesKeyValueStore(context.getSharedPreferences("peering_hub", Context.MODE_PRIVATE), context.preferenceWrites())
        HubTabsPresenter(HubTab.entries, store).select(HubTab.valueOf(pending.tool.name.uppercase()))
        wiring.pendingTool = null
        context.startActivity(Intent(context, HubActivity::class.java))
    }
}

/** A shell can only be chosen once the computer has listed it; one that never appears has been closed. */
private suspend fun select(current: ActiveSession, resume: LastActivity?) {
    when (resume?.kind) {
        LastActivity.Kind.Chat -> current.controller.agentChat?.select(resume.id)
        LastActivity.Kind.Terminal -> current.controller.terminals?.let { terminals ->
            val listed = withTimeoutOrNull(3_000) { terminals.state.first { state -> state.tabs.any { it.id == resume.id } } }
            if (listed != null) terminals.select(resume.id)
        }
        null -> Unit
    }
}
