package pl.dmq.peering.ui.wiring

import pl.dmq.peering.DebugLog
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import pl.dmq.peering.session.controller.ConnectTarget
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.hosts.HostDirectory
import pl.dmq.peering.session.hosts.HostMacAddresses

/**
 * The sessions that are open, one of them shown. Connecting to another computer keeps the rest connected without their
 * picture. Each computer is remembered under the name it gives itself when a session to it becomes ready. A dialled
 * address with no known device ID is not remembered.
 */
internal class SessionHolder(
    private val factory: SessionOpener,
    private val directory: HostDirectory,
    private val scope: CoroutineScope,
    private val macAddresses: HostMacAddresses? = null,
) {
    private val current = MutableStateFlow<ActiveSession?>(null)
    private val opened = MutableStateFlow<List<ActiveSession>>(emptyList())
    private val watches = mutableMapOf<ActiveSession, List<Job>>()

    val active: StateFlow<ActiveSession?> = current.asStateFlow()
    val open: StateFlow<List<ActiveSession>> = opened.asStateFlow()

    fun connect(target: ConnectTarget): ActiveSession {
        opened.value.filterNot { it.isHolding }.forEach(::drop)
        val same = opened.value.firstOrNull { target.hostId != null && it.target.hostId == target.hostId }
        if (same != null && same.target == target) {
            activate(same)
            return same
        }
        same?.let(::drop)
        current.value?.setShown(false)
        val session = factory.open(target, scope)
        session.setShown(true)
        opened.value += session
        current.value = session
        watches[session] = listOf(remember(session), logFailures(session))
        session.controller.connect()
        return session
    }

    fun activate(session: ActiveSession) {
        if (current.value === session || session !in opened.value) return
        current.value?.setShown(false)
        session.setShown(true)
        current.value = session
    }

    /** Ends one computer's session; if it was the one shown, another open one takes its place. */
    fun close(session: ActiveSession) {
        if (session !in opened.value) return
        val wasShown = current.value === session
        drop(session)
        if (wasShown) opened.value.lastOrNull { it.isHolding }?.let(::activate)
    }

    fun end() {
        DebugLog.d(TAG) { "session ended by the user" }
        opened.value.forEach(::drop)
    }

    private fun drop(session: ActiveSession) {
        session.close()
        watches.remove(session)?.forEach(Job::cancel)
        opened.value -= session
        if (current.value === session) current.value = null
    }

    private val ActiveSession.isHolding: Boolean
        get() = controller.state.value.phase.let { it !is SessionPhase.Failed && it != SessionPhase.Ended }

    private fun remember(session: ActiveSession): Job = scope.launch {
        session.controller.state
            .map { it.phase }
            .filterIsInstance<SessionPhase.Ready>()
            .distinctUntilChanged()
            .collect { ready ->
                DebugLog.d(TAG) { "session ready on ${ready.path}" }
                session.target.hostId?.let {
                    directory.remember(it, ready.hostName, ready.path)
                    macAddresses?.remember(it, ready.macAddresses)
                }
            }
    }

    private fun logFailures(session: ActiveSession): Job = scope.launch {
        session.controller.state
            .map { it.phase }
            .filterIsInstance<SessionPhase.Failed>()
            .distinctUntilChanged()
            .collect { failed -> DebugLog.w(TAG, { "session failed: ${failed.reason.javaClass.simpleName}" }) }
    }

    private companion object {
        const val TAG = "PeeringSession"
    }
}
