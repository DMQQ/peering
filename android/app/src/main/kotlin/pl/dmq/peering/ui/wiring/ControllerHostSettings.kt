package pl.dmq.peering.ui.wiring

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import pl.dmq.peering.feature.settings.HostSettingsPort
import pl.dmq.peering.session.connection.HostCapability
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.controller.SessionUiState
import pl.dmq.peering.session.controller.changeHostSettings
import pl.dmq.peering.session.controller.refreshHostSettings
import pl.dmq.peering.session.screen.HostSettingsForm
import pl.dmq.peering.session.screen.PhoneStreamChoices
import pl.dmq.peering.wire.HostSettings

/** Whether the session is one that takes settings right now. */
internal fun SessionUiState.takesHostSettings(): Boolean =
    (phase as? SessionPhase.Ready)?.capabilities?.contains(HostCapability.AcceptsHostSettings) == true

/** [HostSettingsPort] over whatever session is running; with none, a change is only remembered for the next one. */
@OptIn(ExperimentalCoroutinesApi::class)
internal class ControllerHostSettings(
    private val holder: SessionHolder,
    private val choices: PhoneStreamChoices,
    scope: CoroutineScope,
) : HostSettingsPort {
    private val changes = MutableStateFlow(0)
    private val session = holder.active.flatMapLatest { active -> active?.controller?.state ?: flowOf(SessionUiState()) }

    override val form: StateFlow<HostSettingsForm> = combine(session, changes) { state, _ -> formOf(state) }
        .stateIn(scope, SharingStarted.Eagerly, formOf(SessionUiState()))

    override fun refresh() {
        holder.active.value?.controller?.refreshHostSettings()
    }

    override fun change(patch: HostSettings) {
        holder.active.value?.controller?.changeHostSettings(patch) ?: choices.remember(patch)
        changes.update { it + 1 }
    }

    private fun formOf(state: SessionUiState) =
        HostSettingsForm(choices.patch, state.hostSettings.takeIf { state.takesHostSettings() }, state.takesHostSettings())
}
