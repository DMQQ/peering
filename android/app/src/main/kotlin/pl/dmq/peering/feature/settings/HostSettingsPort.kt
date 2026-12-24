package pl.dmq.peering.feature.settings

import kotlinx.coroutines.flow.StateFlow
import pl.dmq.peering.session.screen.HostSettingsForm
import pl.dmq.peering.wire.HostSettings

/** The computer's settings as the Settings tab reads and changes them, connected or not. */
interface HostSettingsPort {
    val form: StateFlow<HostSettingsForm>

    /** Asks a connected computer to report its settings again. */
    fun refresh()

    fun change(patch: HostSettings)
}
