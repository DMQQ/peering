package pl.dmq.peering.session.controller

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import pl.dmq.peering.session.agent.declaredAgents
import pl.dmq.peering.session.agent.AgentChat
import pl.dmq.peering.session.clipboard.ClipboardContent
import pl.dmq.peering.session.clipboard.ClipboardDirection
import pl.dmq.peering.session.clipboard.ClipboardHistory
import pl.dmq.peering.session.clipboard.ClipboardPush
import pl.dmq.peering.session.connection.HostCapability
import pl.dmq.peering.session.files.FileBrowser
import pl.dmq.peering.session.preview.PreviewProxyClient
import pl.dmq.peering.session.terminal.TerminalSessions
import pl.dmq.peering.session.history.SessionHistory
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.video.SourceSelection
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.PushClipboard
import pl.dmq.peering.wire.RemoteCommand
import pl.dmq.peering.wire.SetCaptureSource
import pl.dmq.peering.wire.SetVideoEnabled

/**
 * One phone's session with one host, run as a single coroutine tree in [scope]. It connects, pairs when asked, serves the
 * session, and reconnects on the backoff ladder when the link drops, resuming the source the user chose. Call its
 * methods on the scope's dispatcher: the session's state is not guarded by a lock.
 *
 * Commands are accepted only while a session is ready. A command offered earlier is refused rather than held, so no
 * input reaches a host before it has declared what the input needs.
 */
class SessionController(
    private val scope: CoroutineScope,
    private val target: ConnectTarget,
    internal val ports: SessionPorts,
    private val history: SessionHistory,
) {
    init {
        require(target !is ConnectTarget.Relay || ports.relay != null) { "a relay target needs the relay ports" }
    }

    private val mutableState = MutableStateFlow(SessionUiState())
    val state: StateFlow<SessionUiState> = mutableState.asStateFlow()

    private val selection = SourceSelection()
    private var reconnect = ReconnectSupervisor(ports.clock)
    private var job: Job? = null
    private var handoverJob: Job? = null
    private var pictureEnabled = true
    private var backgrounded = false
    private var isLeaving = false
    private val returnProbe = ReturnProbe()
    private val recorder = SessionRecorder(ports, history)
    private val prompt = PairingPrompt(target, ::update)
    private val services: SessionServices = SessionServices(ports) { runner.link }
    private val runner = LinkRunner(target, ports, selection, services, recorder, prompt, ::update, ::pictureArrived, ::publish, ::linkReady) { backgrounded }
    private val handover = LanHandover(target, ports)
    internal val link: ConnectedLink? get() = runner.link
    private val recovery = SessionRecovery(ports.clock)

    /** The agent chat, present once a session has been ready. */
    val agentChat: AgentChat? get() = services.agentChat

    /** The file browser, present once a session has been ready. */
    val files: FileBrowser? get() = services.fileBrowser

    /** The shells of the computer, present once a session has been ready. */
    val terminals: TerminalSessions? get() = services.terminals

    /** The web preview's way to the computer's loopback; null until a session has been ready. */
    val preview: PreviewProxyClient? get() = services.preview

    /** The agent ids the host declared for chats (Claude Code and Codex for a host that predates the list), or none while no session is ready. */
    val declaredAgentIDs: List<String> get() = link?.hello?.let(::declaredAgents).orEmpty()

    /** Whether the host runs scheduled agent routines: a Mac does, a Windows host does not. */
    val routinesOffered: Boolean get() = link?.hello?.let(HostCapability.MacControls::declaredBy) == true

    /** Starts the session. Does nothing while one is already running. [takingOver] asks a paired computer to drop the phone using it. */
    fun connect(takingOver: Boolean = false) {
        if (job?.isActive == true) return
        isLeaving = false
        runner.takesOverNextDial = takingOver
        runner.forgetReadiness()
        reconnect = ReconnectSupervisor(ports.clock)
        recorder.restartTiming()
        recorder.mark("connect requested")
        update { it.copy(phase = SessionPhase.Connecting(target.path)) }
        job = scope.launch { lifecycle() }
        handoverJob?.cancel()
        handoverJob = scope.launch { handover.watch(state.map { handoverPath(it) }, ::moveToLan) }
    }

    /** The six digits the user typed. Ignored, and read as a mismatch, when no code is awaited. */
    fun submitPairingCode(digits: String): CodeCheck = prompt.submit(digits, null)

    /** The code read from the Mac's QR code, with the secret it carried. */
    fun submitScannedPairingCode(code: String, secret: ByteArray?): CodeCheck = prompt.submit(code, secret)

    /** Sends [command] to the host. False when the session is not ready or the host did not declare what it needs. */
    fun send(command: RemoteCommand): Boolean {
        if (command is SetCaptureSource) return chooseSource(command.source)
        val live = link ?: return false
        if (!accepts(live, command)) return false
        live.commands.offer(command)
        if (command is PushClipboard) ports.clipboardHistory.record(ClipboardContent.Text(command.text), ClipboardDirection.TO_COMPUTER)
        return true
    }

    /** The clipboards that moved, newest first. It outlives the session when the ports share one history. */
    val clipboardHistory: ClipboardHistory get() = ports.clipboardHistory

    /** Sends a picture to the computer's clipboard. */
    fun sendClipboardImage(png: ByteArray): ClipboardPush = link?.sendClipboardImage(png) ?: ClipboardPush.NotReady

    /** Switches the picture to [source] and remembers it for a reconnect. False when the switch cannot be sent. */
    fun chooseSource(source: CaptureSource): Boolean {
        val live = link ?: return false
        if (!accepts(live, SetCaptureSource(source))) return false
        live.commands.offer(selection.choose(source))
        update { it.copy(activeSource = selection.chosen, rememberedMosaic = selection.rememberedMosaic) }
        return true
    }

    /** Leaves an arrangement for the computer's first display and forgets it, so it is not offered as a way back. */
    fun closeMosaic() {
        val display = state.value.catalogue?.displays?.firstOrNull() ?: return
        if (!chooseSource(display.source)) return
        selection.forgetMosaic()
        update { it.copy(rememberedMosaic = null) }
    }

    /**
     * Pauses or resumes the host's video. The picture reads as paused only when the host accepted the change. Asked
     * between links, the choice is kept and the next link sends it; that link is the only place a pause is sent again.
     */
    fun setPictureEnabled(enabled: Boolean): Boolean {
        val sent = send(SetVideoEnabled(enabled))
        if (sent) {
            pictureEnabled = enabled
            link?.notePictureEnabled(enabled)
            link?.let(::publish)
        } else if (link == null) {
            pictureEnabled = enabled
        }
        return sent
    }

    /** The person answered a file offer, by fetching it or by dismissing it. */
    fun dismissFileOffer(id: String) {
        val live = link ?: return
        live.reports.fileOffers.dismiss(id)
        publish(live)
    }

    /** Starts the next reconnect attempt now; does nothing unless the phone is waiting between attempts. */
    fun retryNow() = reconnect.retryNow()

    /** Reopens the picture after it stalled or failed. False when no session is running. */
    fun retryPicture(): Boolean {
        val live = link ?: return false
        live.retryPicture()
        publish(live)
        return true
    }

    /**
     * Tells the host the phone left or returned to the foreground. Sent only while a session is ready and the host declared
     * it; the last state is also sent to a link that becomes ready later, so a reconnect while away stays quiet.
     */
    fun clientBackgrounded(background: Boolean) {
        backgrounded = background
        link?.reportBackground(background, probeNow = !background && returnProbe.onReturn())
    }

    /** Sound was muted or unmuted, or the app left or returned to the screen: the computer is told whether to send it. */
    fun soundWantedChanged() {
        link?.hostSound?.sync(ports.soundWanted())
    }

    /** The system is short of memory: shells and conversations give up what they only keep as scrollback. */
    fun trimMemory() {
        services.terminals?.trimMemory()
        services.agentChat?.trimMemory()
    }

    /** Applies the stream quality to the live session. False when no session is running. */
    fun setQuality(choice: QualityChoice): Boolean {
        val live = link ?: return false
        live.applyQuality(choice, QualityCeiling.of(live.path, ports.quality.unlimitedRelay(), ports.quality.powerSaving()), ports.quality.powerSaving())
        link?.let(::publish)
        return true
    }

    /** Battery saver or the device's heat changed: the rate and frame rate are sent again under the ceiling as it now stands. */
    fun powerSavingChanged() {
        setQuality(ports.quality.choice())
    }

    /** The network moved: the ladder starts again from its shortest step and a dial in flight starts over on the new network. */
    fun networkChanged() {
        returnProbe.networkMoved(backgrounded)
        reconnect.networkChanged()
        ports.relay?.signalling?.drop()
        runner.networkMoved()
        val live = link ?: return
        // A QUIC connection moves with the phone and keeps the session; any other is left to the reconnect ladder.
        live.followNetwork()
        // A QUIC connection finds the local network by itself and moves there without a new session.
        if (live.route.quic) return
        scope.launch {
            if (handover.worthMovingFrom(live.path) && link === live) moveToLan()
        }
    }

    private fun handoverPath(state: SessionUiState): SessionRecord.Path? =
        (state.phase as? SessionPhase.Ready)?.path.takeUnless { link?.route?.quic == true }

    private fun moveToLan() {
        recorder.note("the host is on this network now, moving to it")
        runner.endLink(LinkEnd.Lost(LostLink.LeftForAnotherPath))
    }

    /** Ends the session now. The phone does not reconnect afterwards. */
    fun disconnect() = stop(SessionPhase.Ended)

    /** Ends the session as [disconnect] does, after asking the computer to unpair this phone. False when it was not told, as while no session is ready. */
    suspend fun disconnectForgetting(): Boolean {
        val live = link
        isLeaving = true
        try {
            return live?.askToForget() == true
        } finally {
            disconnect()
            isLeaving = false
        }
    }

    /**
     * Abandons a connection or pairing that has not become a session: the host is told when it waits on this phone, the
     * connection is closed, and the phase returns to [SessionPhase.Idle]. Does nothing once a session is ready or failed.
     */
    fun cancelPairing() {
        val phase = state.value.phase
        if (phase is SessionPhase.Connecting || phase is SessionPhase.EnteringPairingCode) stop(SessionPhase.Idle)
    }

    private fun stop(phase: SessionPhase) {
        if (job?.isActive != true && !isLeaving) return
        // The handshake tells the host and ends the link itself, so its decline is written before the close.
        if (!runner.cancelHandshake()) job?.cancel()
        handoverJob?.cancel()
        recorder.end(SessionRecord.EndReason.USER_ENDED)
        update { it.copy(phase = phase) }
        refreshRecovery()
    }

    private suspend fun lifecycle() {
        while (true) {
            val outcome = runner.run()
            // A computer asked to forget this phone hangs up, and a redial would ask it for a new pairing.
            if (isLeaving) return
            when (outcome) {
                LinkOutcome.Cancelled -> return
                LinkOutcome.Redial -> continue
                is LinkOutcome.Refused -> return fail(outcome.failure)
                is LinkOutcome.Unreachable -> if (runner.everReady) update { it.copy(lastFailure = outcome.failure) } else return fail(outcome.failure)
                is LinkOutcome.Ended -> when (val end = outcome.end) {
                    LinkEnd.HostStopped -> return stopped()
                    is LinkEnd.Terminal -> return fail(end.failure)
                    is LinkEnd.Lost -> {
                        if (outcome.run?.let { reconnect.keepsDropping(end.how, it) } == true) return fail(SessionFailure.KeepsDropping)
                        update { it.copy(lastFailure = null) }
                    }
                }
            }
            val step = reconnect.nextStep() ?: return fail(SessionFailure.ConnectionLost)
            update { it.copy(phase = SessionPhase.Reconnecting(reconnect.attempt)) }
            refreshRecovery()
            try {
                reconnect.waitFor(step) { due -> update { it.copy(nextAttemptAtSeconds = due) } }
            } finally {
                update { it.copy(nextAttemptAtSeconds = null) }
            }
        }
    }

    /** A new link starts with the host's video on, so a pause chosen on an earlier link is sent again, or forgotten when this host cannot pause. */
    private fun linkReady() {
        reconnect.linkReady()
        update { it.copy(lastFailure = null, handshaking = false) }
        if (!pictureEnabled && !setPictureEnabled(false)) pictureEnabled = true
    }

    private fun pictureArrived() {
        reconnect.pictureArrived()
        link?.let(::publish)
    }

    private fun refreshRecovery() {
        val stage = recovery.refresh(state.value.phase, link, reconnect.attempt, target.path == SessionRecord.Path.RELAY)
        update { it.copy(recovery = stage) }
    }

    internal fun publish(live: ConnectedLink) {
        val stage = recovery.refresh(state.value.phase, live, reconnect.attempt, target.path == SessionRecord.Path.RELAY)
        update { it.showingLink(live, stage, selection, !pictureEnabled, ports.quality) }
    }

    private fun accepts(live: ConnectedLink, command: RemoteCommand): Boolean {
        val required = HostCapability.requiredBy(command) ?: return true
        return required.declaredBy(live.hello)
    }

    private fun stopped() {
        recorder.end(SessionRecord.EndReason.HOST_STOPPED)
        update { it.copy(phase = SessionPhase.Ended) }
        refreshRecovery()
    }

    private fun fail(failure: SessionFailure) {
        val reason = if (failure == SessionFailure.ConnectionLost || failure == SessionFailure.KeepsDropping) {
            SessionRecord.EndReason.CONNECTION_LOST
        } else {
            SessionRecord.EndReason.FAILED
        }
        recorder.end(reason)
        update { it.copy(phase = SessionPhase.Failed(failure, failure.canRetry)) }
        refreshRecovery()
    }

    private fun update(transform: (SessionUiState) -> SessionUiState) {
        mutableState.update(transform)
    }
}
