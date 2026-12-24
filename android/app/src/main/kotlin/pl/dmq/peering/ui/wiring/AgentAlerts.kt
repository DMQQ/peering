package pl.dmq.peering.ui.wiring

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.merge
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import pl.dmq.peering.background.LimitWarningNotice
import pl.dmq.peering.feature.settings.DevicePreferences

/** Tells every open computer a changed alert preference, and posts the five-hour warning while the app is away. */
internal class AgentAlerts(
    private val context: Context,
    private val open: StateFlow<List<ActiveSession>>,
    private val devicePrefs: DevicePreferences,
    private val foreground: Flow<Boolean>,
) {
    @OptIn(ExperimentalCoroutinesApi::class)
    fun start(scope: CoroutineScope) {
        scope.launch {
            devicePrefs.prefs.map { it.decisionsOnlyAlerts }.distinctUntilChanged().drop(1).collect {
                open.value.forEach { it.controller.agentChat?.guard?.sendAlertPreference() }
            }
        }
        val visible = foreground.stateIn(scope, SharingStarted.Eagerly, true)
        scope.launch {
            open.flatMapLatest { sessions -> merge(*sessions.map(::warnings).toTypedArray()) }.collect { warning ->
                if (!visible.value) LimitWarningNotice.post(context, warning)
            }
        }
    }

    /** A session has no agent chat until its first link is up. */
    @OptIn(ExperimentalCoroutinesApi::class)
    private fun warnings(session: ActiveSession) = session.controller.state
        .map { session.controller.agentChat?.guard }
        .distinctUntilChanged()
        .flatMapLatest { guard -> guard?.warnings ?: emptyFlow() }
}
