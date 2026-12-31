package pl.dmq.peering.ui.wiring

import pl.dmq.peering.session.history.LaunchResume
import pl.dmq.peering.feature.connect.HomeFailure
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
import pl.dmq.peering.session.hosts.HostPictures
import pl.dmq.peering.session.hosts.UnpairDelivery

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
    private val resume: LaunchResume? = null,
    private val unpairs: UnpairDelivery? = null,
    private val pictures: HostPictures? = null,
) {
    private val current = MutableStateFlow<ActiveSession?>(null)
    private val opened = MutableStateFlow<List<ActiveSession>>(emptyList())
    private val watches = mutableMapOf<ActiveSession, List<Job>>()

    val active: StateFlow<ActiveSession?> = current.asStateFlow()
    val open: StateFlow<List<ActiveSession>> = opened.asStateFlow()

    private val lastFailure = MutableStateFlow<HomeFailure?>(null)

    /** Why the latest session failed, kept past its end until the person dismisses it or connects again. */
    val failure: StateFlow<HomeFailure?> = lastFailure.asStateFlow()

    /** What the latest session dialled. */
    var lastTarget: ConnectTarget? = null
        private set

    fun acknowledgeFailure() {
        lastFailure.value = null
    }

    fun connect(target: ConnectTarget, takingOver: Boolean = false): ActiveSession {
        opened.value.filterNot { it.isHolding }.forEach { drop(it) }
        val same = opened.value.firstOrNull { target.hostId != null && it.target.hostId == target.hostId }
        if (same != null && same.target == target && !takingOver) {
            activate(same)
            return same
        }
        same?.let { drop(it) }
        current.value?.setShown(false)
        target.hostId?.let { unpairs?.pause(it) }
        val session = factory.open(target, scope)
        session.setShown(true)
        opened.value += session
        current.value = session
        lastTarget = target
        lastFailure.value = null
        watches[session] = listOf(remember(session), watchFailures(session))
        session.controller.connect(takingOver)
        return session
    }

    fun activate(session: ActiveSession) {
        if (current.value === session || session !in opened.value) return
        current.value?.setShown(false)
        session.setShown(true)
        current.value = session
        remembersForLaunch(session)
    }

    private fun remembersForLaunch(session: ActiveSession) {
        val hostId = session.target.hostId ?: return
        if (session.controller.state.value.phase is SessionPhase.Ready) resume?.opened(hostId)
    }

    /** Ends one computer's session; if it was the one shown, another open one takes its place. */
    fun close(session: ActiveSession) = leave(session, ActiveSession::close)

    /** Every computer a session is open or being opened with. */
    val hostsInUse: Set<String> get() = opened.value.filter { it.isHolding }.mapNotNull { it.hostId }.toSet()

    /** Takes every session with [hostId] off the list. One that is ready is returned still open, for the caller to say goodbye over and close. */
    fun release(hostId: String): ActiveSession? {
        val sessions = opened.value.filter { it.hostId == hostId }
        val ready = sessions.firstOrNull { it.controller.state.value.phase is SessionPhase.Ready }
        for (session in sessions) leave(session) { if (it !== ready) it.close() }
        return ready
    }

    private fun leave(session: ActiveSession, closing: (ActiveSession) -> Unit) {
        if (session !in opened.value) return
        val wasShown = current.value === session
        drop(session, closing)
        if (!wasShown) return
        val next = opened.value.lastOrNull { it.isHolding }
        if (next == null) resume?.ended() else activate(next)
    }

    fun end() {
        DebugLog.d(TAG) { "session ended by the user" }
        resume?.ended()
        opened.value.forEach { drop(it) }
    }

    private fun drop(session: ActiveSession, closing: (ActiveSession) -> Unit = ActiveSession::close) {
        closing(session)
        watches.remove(session)?.forEach(Job::cancel)
        opened.value -= session
        if (current.value === session) current.value = null
    }

    /** A computer dialled by address alone is known once its session is ready. */
    private val ActiveSession.hostId: String?
        get() = target.hostId ?: (controller.state.value.phase as? SessionPhase.Ready)?.hostId

    private val ActiveSession.isHolding: Boolean
        get() = controller.state.value.phase.let { it !is SessionPhase.Failed && it != SessionPhase.Ended }

    private fun remember(session: ActiveSession): Job = scope.launch {
        session.controller.state
            .map { it.phase }
            .filterIsInstance<SessionPhase.Ready>()
            .distinctUntilChanged()
            .collect { ready ->
                DebugLog.d(TAG) { "session ready on ${ready.path}" }
                session.target.hostId?.let { if (current.value === session) resume?.opened(it) }
                (session.target.hostId ?: ready.hostId)?.let {
                    directory.remember(it, ready.hostName, ready.path)
                    macAddresses?.remember(it, ready.macAddresses)
                    pictures?.remember(it, ready.model, ready.isWindows)
                    unpairs?.paired(it)
                }
            }
    }

    private fun watchFailures(session: ActiveSession): Job = scope.launch {
        val target = session.target
        var path = target.path
        session.controller.state
            .map { it.phase }
            .distinctUntilChanged()
            .collect { phase ->
                when (phase) {
                    is SessionPhase.Connecting -> path = phase.path
                    is SessionPhase.Ready -> path = phase.path
                    is SessionPhase.Failed -> {
                        DebugLog.w(TAG, { "session failed: ${phase.reason.javaClass.simpleName}" })
                        val pairingId = target.hostId.takeIf { target is ConnectTarget.Pairing }
                        lastFailure.value = HomeFailure(phase.reason, path, target.hostId, pairingId)
                        if (current.value === session) resume?.failed(phase.reason)
                    }
                    else -> Unit
                }
            }
    }

    private companion object {
        const val TAG = "PeeringSession"
    }
}
