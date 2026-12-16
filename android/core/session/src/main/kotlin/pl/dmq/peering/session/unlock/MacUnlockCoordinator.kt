package pl.dmq.peering.session.unlock

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import pl.dmq.peering.wire.NoticePayload

/**
 * Which computer's password sheet is up, and whether each computer has had it for its current lock. One for the whole
 * app, so a closed sheet stays closed across a reconnect to the same lock. Call it from the main thread.
 */
class MacUnlockCoordinator {
    data class Presented(val hostId: String, val purpose: MacPasswordPurpose)

    private val gates = mutableMapOf<String, MacUnlockGate>()
    private val mutablePresented = MutableStateFlow<Presented?>(null)

    val presented: StateFlow<Presented?> = mutablePresented.asStateFlow()

    private var requestedHostId: String? = null

    fun observe(notice: NoticePayload?, hostId: String) {
        val gate = gates.getOrPut(hostId) { MacUnlockGate() }
        var shows = gate.observe(notice)
        if (requestedHostId == hostId && gate.request(notice)) {
            requestedHostId = null
            shows = true
        }
        val promptShows = gate.observePrompt(notice)
        if (promptShows && !shows) mutablePresented.value = Presented(hostId, MacPasswordPurpose.Authorize)
        if (shows) mutablePresented.value = Presented(hostId, MacPasswordPurpose.Unlock)
        val current = mutablePresented.value ?: return
        // Each purpose ends with its own notice going away: a prompt answered is not an unlocked computer.
        val finished = if (current.purpose == MacPasswordPurpose.Authorize) {
            !MacUnlockGate.isAskingForPassword(notice)
        } else {
            !MacUnlockGate.isLocked(notice)
        }
        if (finished && current.hostId == hostId) mutablePresented.value = null
    }

    /** An explicit ask for this computer's sheet, honoured by the next notice that says it is locked. */
    fun request(hostId: String) {
        requestedHostId = hostId
    }

    /** The lock card's Unlock button: the sheet again, however many times it was closed. */
    fun show(hostId: String) {
        mutablePresented.value = Presented(hostId, MacPasswordPurpose.Unlock)
    }

    /** The password prompt card's own button: typing into the window that asked rather than waking the lock screen. */
    fun showAuthorization(hostId: String) {
        mutablePresented.value = Presented(hostId, MacPasswordPurpose.Authorize)
    }

    fun dismiss() {
        mutablePresented.value = null
    }
}
