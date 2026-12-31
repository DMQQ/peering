package pl.dmq.peering.session.controller

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.async
import kotlinx.coroutines.cancelChildren
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.supervisorScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.channels.ReceiveChannel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import pl.dmq.peering.session.connection.ClientConfig
import pl.dmq.peering.session.connection.FailureReason
import pl.dmq.peering.session.connection.HostCapability
import pl.dmq.peering.session.connection.isFromWindows
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.relay.RelayConnect
import pl.dmq.peering.session.video.SourceSelection
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.ServerHello
import pl.dmq.peering.wire.SetHostSettings
import kotlin.coroutines.coroutineContext

/** Holds one control connection at a time: opens the route, runs the handshake, serves the session and tears it all down. */
internal class LinkRunner(
    private val target: ConnectTarget,
    private val ports: SessionPorts,
    private val selection: SourceSelection,
    private val services: SessionServices,
    private val recorder: SessionRecorder,
    private val prompt: PairingPrompt,
    private val update: ((SessionUiState) -> SessionUiState) -> Unit,
    private val onPicture: () -> Unit,
    private val publish: (ConnectedLink) -> Unit,
    private val onReady: () -> Unit,
    private val phoneBackgrounded: () -> Boolean,
) {
    /** The session being served, or null between links. */
    var link: ConnectedLink? = null
        private set

    /** Whether any link has become ready since [forgetReadiness]; an unreachable first dial fails, a later one retries. */
    var everReady = false
        private set

    /** Set by the person for the next dial alone. */
    var takesOverNextDial = false

    private var takesOver = false
    private var activeHandshake: SessionHandshake? = null
    private var currentEnd: CompletableDeferred<LinkEnd>? = null
    private var dialling: Deferred<OpenedRoute>? = null
    private var addressesStale = false

    fun forgetReadiness() {
        everReady = false
    }

    /** Cancels a handshake in progress, telling the host when it waits on this phone. False when none is running. */
    fun cancelHandshake(): Boolean {
        val shaking = activeHandshake ?: return false
        shaking.cancel()
        return true
    }

    /** Ends the link being served as [end]; the lifecycle then decides whether to dial again. */
    fun endLink(end: LinkEnd) {
        currentEnd?.complete(end)
    }

    /**
     * The network moved: the addresses learned on the old one are not trusted again, and a dial in flight is abandoned
     * so [run] reports [LinkOutcome.Redial].
     */
    fun networkMoved() {
        addressesStale = true
        dialling?.cancel()
    }

    /** One attempt at a control connection, from opening the route until the link ends. */
    suspend fun run(): LinkOutcome = coroutineScope {
        takesOver = takesOverNextDial
        takesOverNextDial = false
        if (pinIsHidden()) return@coroutineScope LinkOutcome.Unreachable(SessionFailure.Handshake(FailureReason.PinsUnreadable))
        val route = try {
            dial()
        } catch (failure: CancellationException) {
            currentCoroutineContext().ensureActive()
            return@coroutineScope LinkOutcome.Redial
        } catch (failure: ConnectFailure) {
            return@coroutineScope if (failure.failure.canRetry) {
                LinkOutcome.Unreachable(failure.failure)
            } else {
                LinkOutcome.Refused(failure.failure)
            }
        }
        recorder.note("control connection open over ${route.path}")
        recorder.mark("dial finished")
        update {
            val phase = if (it.phase is SessionPhase.Connecting) SessionPhase.Connecting(route.path) else it.phase
            it.copy(phase = phase, handshaking = true)
        }
        try {
            serveRoute(route)
        } finally {
            update { it.copy(handshaking = false) }
            coroutineContext.cancelChildren()
            if (link != null) ports.sink.onStop()
            link = null
            currentEnd = null
            services.preview?.failAll()
            services.fileBrowser?.onLinkLost()
            route.transport.close()
        }
    }

    /** Read as "no pin", an unreadable store would dial unpinned and tell the host this phone lost its pairing. */
    private fun pinIsHidden(): Boolean {
        val hostId = target.hostId ?: return false
        return ports.pins.pin(hostId) == null && ports.pins.isUnreadable
    }

    /** A failure of the dial must not cancel the caller, so it runs under a supervisor and is awaited. */
    private suspend fun dial(): OpenedRoute = supervisorScope {
        val reuseDiscovered = !everReady && !addressesStale
        val attempt = async { RouteOpener(target, ports, recorder::note, reuseDiscovered).open() }
        dialling = attempt
        try {
            attempt.await().also { addressesStale = false }
        } finally {
            dialling = null
        }
    }

    private suspend fun CoroutineScope.serveRoute(route: OpenedRoute): LinkOutcome {
        val ended = CompletableDeferred<LinkEnd>()
        currentEnd = ended
        val frames = ReaderLoop.inbound()
        val proof = HostProof(route.transport::frameJudged)
        val writer = WriterLoop(route.transport, recorder.tally) { recorder.note("dropped a ${it.kind} frame of ${it.payload.size} bytes, over the control limit") }
        launchLinkTask(ended, recorder::note) { writer.run() }
        launchLinkTask(ended, recorder::note) {
            withContext(ports.readerContext) {
                ReaderLoop(route.transport.received, frames, recorder.tally, proof) {
                    ended.complete(LinkEnd.Terminal(SessionFailure.MalformedFrame))
                }.run()
            }
        }
        val hello = when (val result = handshake(route, writer, frames, proof)) {
            is HandshakeOutcome.Ready -> result.hello
            is HandshakeOutcome.Refused -> {
                writer.flush()
                return LinkOutcome.Refused(SessionFailure.Handshake(result.reason))
            }
            HandshakeOutcome.Cancelled -> {
                writer.flush()
                return LinkOutcome.Cancelled
            }
            is HandshakeOutcome.Lost -> return terminalEnd(ended)?.let { LinkOutcome.Ended(it, run = null) }
                ?: LinkOutcome.Unreachable(SessionFailure.ConnectionFailed(ConnectFailureKind.Closed, result.detail))
        }
        val live = startSession(hello, route, writer, frames)
        with(live) { serve(ended) { leaveLostSource(live) } }
        return LinkOutcome.Ended(ended.await(), live.run)
    }

    /** A window or app the Mac closed leaves the picture on the first display once its grace has passed, then the state is published as usual. */
    private fun leaveLostSource(live: ConnectedLink) {
        selection.tick(ports.clock.monotonicSeconds())?.let(live.commands::offer)
        publish(live)
    }

    private suspend fun handshake(
        route: OpenedRoute,
        writer: WriterLoop,
        frames: ReceiveChannel<Frame>,
        proof: HostProof,
    ): HandshakeOutcome {
        val serverKey = route.transport.peerPublicKey()
            ?: return HandshakeOutcome.Lost("The host closed the connection before it identified itself")
        val config = ClientConfig(
            clientId = ports.identity.clientId,
            clientName = ports.clientName,
            dialledHostId = target.hostId,
            serverKey = serverKey,
            resumeSource = selection.resumeSourceJson(),
            clientPlatform = CLIENT_PLATFORM,
            videoCodecs = ports.videoCodecs,
            acceptsFileOffers = ports.acceptsFileOffers,
            readsWallpaper = ports.readsWallpaper,
            readsHostSettings = true,
            takesOver = takesOver,
            supportsDirectCandidates = route.quic,
        )
        val shaking = SessionHandshake(
            config = config,
            pins = ports.pins,
            random = ports.random,
            frames = frames,
            pairingSecret = (target as? ConnectTarget.Pairing)?.qrSecret,
            sendFrame = writer::enqueue,
            onJudged = proof::judged,
            awaitDecision = prompt::await,
        )
        activeHandshake = shaking
        try {
            return shaking.run()
        } finally {
            activeHandshake = null
        }
    }

    /** The end a link reached through a malformed frame, which closes the frames before the handshake can read that. */
    private fun terminalEnd(ended: CompletableDeferred<LinkEnd>): LinkEnd.Terminal? =
        if (ended.isCompleted) ended.getCompleted() as? LinkEnd.Terminal else null

    private fun startSession(
        hello: ServerHello,
        route: OpenedRoute,
        writer: WriterLoop,
        frames: ReceiveChannel<Frame>,
    ): ConnectedLink {
        services.attach(hello)
        val live = connectedLink(hello, route, writer, frames)
        link = live
        everReady = true
        onReady()
        if (phoneBackgrounded()) live.reportBackground(true)
        live.hostSound.sync(ports.soundWanted())
        // The computer puts its own values back when a phone leaves, so every link sends the choices again.
        if (HostCapability.AcceptsHostSettings.declaredBy(hello)) live.commands.offer(SetHostSettings(ports.streamChoices.patch))
        recorder.note("session ready with ${hello.hostName} over ${route.path}")
        recorder.mark("handshake done")
        if (route.path == SessionRecord.Path.LAN) ports.lanReached(hello.serverID, route.videoPeer)
        recorder.begin(hello, route.path)
        update {
            it.copy(
                phase = SessionPhase.Ready(
                    hostName = hello.hostName,
                    capabilities = HostCapability.entries.filterTo(mutableSetOf()) { capability -> capability.declaredBy(hello) },
                    path = route.path,
                    macAddresses = hello.macAddresses.orEmpty(),
                    hostId = hello.serverID,
                    model = hello.hostModel,
                    isWindows = hello.isFromWindows,
                ),
            )
        }
        return live
    }

    private fun connectedLink(
        hello: ServerHello,
        route: OpenedRoute,
        writer: WriterLoop,
        frames: ReceiveChannel<Frame>,
    ) = ConnectedLink(
        hello = hello,
        route = route,
        clock = ports.clock,
        writer = writer,
        frames = frames,
        sink = ports.sink,
        onPicture = onPicture,
        videoConnector = ports.control,
        selection = selection,
        agent = services.agentChat,
        files = services.fileBrowser,
        terminals = services.terminals,
        preview = services.preview,
        relay = ports.relay?.let { RelayConnect(it.signalling, ports.identity, ports.clock) },
        quality = ports.quality.choice(),
        ceiling = QualityCeiling.of(route.path, ports.quality.unlimitedRelay(), ports.quality.powerSaving()),
        powerSaving = ports.quality.powerSaving(),
        clipboard = ports.clipboardHistory,
        tally = recorder.tally,
        note = recorder::note,
        mark = recorder::mark,
        lanPeerKey = ports.pins.pin(hello.serverID) ?: route.transport.peerPublicKey(),
        acceptsFileOffers = ports.acceptsFileOffers,
        onHostAddresses = { ports.hostAnnounced(hello.serverID, it) },
        readsWallpaper = ports.readsWallpaper,
        quicPath = QuicSessionPath.over(
            hello, route, ports, writer::enqueue, recorder::note,
            mayUseRelay = ports.currentTarget(target).relayAllowed,
            onCarriedOntoRelay = recorder::carriedOntoRelay,
        ),
        onWallpaper = { ports.wallpaperReceived(hello.serverID, it) },
    )
}
