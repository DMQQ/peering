package pl.dmq.peering.session.controller

import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.ReceiveChannel
import kotlinx.coroutines.delay
import pl.dmq.peering.session.screen.VideoCounters
import pl.dmq.peering.session.agent.AgentChat
import pl.dmq.peering.session.clipboard.ClipboardHistory
import pl.dmq.peering.session.clipboard.ClipboardPush
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.connection.SessionCommands
import pl.dmq.peering.session.files.FileBrowser
import pl.dmq.peering.session.preview.PreviewProxyClient
import pl.dmq.peering.session.terminal.TerminalSessions
import pl.dmq.peering.session.history.ByteTally
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.path.PathKind
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.ports.VideoSink
import pl.dmq.peering.session.relay.DirectPathState
import pl.dmq.peering.session.relay.RelayConnect
import pl.dmq.peering.session.video.LanVideoLane
import pl.dmq.peering.session.video.SourceSelection
import pl.dmq.peering.session.video.VideoLanes
import pl.dmq.peering.wire.ClientStatePayload
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.RequestKeyframe
import pl.dmq.peering.wire.WireJson
import pl.dmq.peering.wire.ServerHello
import pl.dmq.peering.wire.QualityTier
import pl.dmq.peering.wire.SetVideoEnabled
import pl.dmq.peering.wire.VideoStreamConfig
import pl.dmq.peering.wire.VideoTransportKind
import kotlin.math.roundToInt
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

/**
 * A control connection whose handshake completed, and the session parts that run on it: pings and the watchdog, the
 * coalesced command writer, the video lanes and the frame router. [serve] runs them until the link ends.
 */
internal class ConnectedLink(
    val hello: ServerHello,
    val route: OpenedRoute,
    private val clock: Clock,
    private val writer: WriterLoop,
    private val frames: ReceiveChannel<Frame>,
    sink: VideoSink,
    onPicture: () -> Unit,
    videoConnector: ControlConnector,
    selection: SourceSelection,
    agent: AgentChat?,
    files: FileBrowser?,
    terminals: TerminalSessions?,
    preview: PreviewProxyClient?,
    relay: RelayConnect?,
    private val quality: QualityChoice,
    private val ceiling: QualityTier,
    private val powerSaving: Boolean,
    private val clipboard: ClipboardHistory,
    private val tally: ByteTally,
    private val note: (String) -> Unit,
    lanPeerKey: ByteArray?,
    private val mark: (String) -> Unit = {},
    acceptsFileOffers: Boolean = false,
    private val onHostAddresses: (List<String>) -> Unit = {},
    readsWallpaper: Boolean = false,
    private val onWallpaper: (ByteArray) -> Unit = {},
    quicPath: RelayedQuicPath? = null,
) {
    private val liveness = LivenessMonitor(clock)
    private val pictureCount = AtomicLong()
    private val readyAtSeconds = clock.monotonicSeconds()
    private val silence = SilenceWatch(clock, liveness, readyAtSeconds) { route.transport.pathReading }
    private val descriptionAsk = DescriptionAsk(clock, mark, ::requestKeyframe)
    val commands = SessionCommands(hello)
    val hostSound = HostSoundRequest(commands::offer)

    init {
        route.transport.onPathValidated {
            silence.pathValidated()
            writer.enqueue(liveness.nextPing())
        }
    }
    @Volatile
    private var firstPictureAtSeconds: Double? = null
    private val seen: () -> Unit = {
        if (firstPictureAtSeconds == null) {
            firstPictureAtSeconds = clock.monotonicSeconds()
            mark("first picture frame reached the decoder")
        }
        // Told once per picture that starts, not per frame: publishing copies the whole session state, and the tick publishes the rest within a quarter of a second.
        val first = !picture.hasSeenPicture
        silence.notePicture()
        pictureCount.incrementAndGet()
        picture.noteSeen()
        if (first) onPicture()
    }
    /** Set from the decoder's thread and read by the command tick, which owns [commands]. */
    private val keyframeWanted = AtomicBoolean(false)
    private val streamRecord = StreamRecord(sink).also { it.onNeedsKeyframe = { keyframeWanted.set(true) } }
    private val lanes = VideoLanes(PictureSink(streamRecord, onPicture = seen), clock, route.videoPeer, route.videoToken)
    private val router = FrameRouter(liveness, commands, lanes, selection, agent, files, terminals, preview, acceptsFileOffers, readsWallpaper)
    private val picture: PictureWatch = PictureWatch(
        clock,
        lane = route.path.takeIf { it == SessionRecord.Path.LAN && !route.quic }?.let {
            LanVideoLane(videoConnector, route.videoPeer, lanPeerKey, PictureSink(streamRecord, selection::onVideoConfig, seen), tally, mark)
        },
    )
    private val steering = QualitySteering(route.path, commands)
    @Volatile
    private var backgrounded = false
    private val direct = LinkDirectPaths(
        lane = route.datagrams?.let { datagrams -> relay?.let { DirectPathRunner(lanes, datagrams, it, route.videoToken) } },
        quic = quicPath,
        liveness = liveness,
        silence = silence,
        send = writer::enqueue,
    )

    /** The route the picture is on: [SessionRecord.Path.DIRECT] once the Mac's own address has authenticated. */
    val path: SessionRecord.Path
        get() = if (direct.laneOpen) SessionRecord.Path.DIRECT else route.path

    val directPathState: DirectPathState? get() = direct.state

    /** Where a QUIC session through the relay went since; null until it moved. Metering and the quality ceiling stay with [path]. */
    val movedPath: PathKind? get() = direct.movedPath

    val videoStream: VideoStreamConfig? get() = streamRecord.config

    /** What the host last reported: notice, prompt, clipboard, pointer, focus, field and file offers. */
    val reports = HostReports(clipboard)

    private val clipboardImages = ClipboardImageSender(writer, clipboard)

    /** Sends a picture to the computer's clipboard and keeps it in the history when it went. */
    fun sendClipboardImage(png: ByteArray): ClipboardPush = clipboardImages.send(png)

    /** Asks the computer to forget this phone; whether the request left. */
    suspend fun askToForget(): Boolean = ForgetRequest.send(hello, writer)

    /** Asks the connection to follow the phone onto its new network; false when it cannot and the usual reconnect applies. */
    fun followNetwork(): Boolean {
        direct.followNetwork()?.let { return it }
        // Noted first: the link thread may report the new path validated before followNetwork returns.
        silence.noteMove(ontoRelay = route.path == SessionRecord.Path.RELAY, awaitsValidation = route.transport.reportsPathValidation)
        val followed = route.transport.followNetwork()
        if (!followed) {
            silence.cancelMove()
            return false
        }
        // The answer to this ping is what the move is judged by, so it must not wait for the next ping tick.
        writer.enqueue(liveness.nextPing())
        return true
    }

    /** The picture's part runs from the first one to the last: one that stopped at ten seconds does not count for the minute after it. */
    val run: LinkRun get() = LinkRun(
        seconds = clock.monotonicSeconds() - readyAtSeconds,
        pictureSeconds = firstPictureAtSeconds?.let { first -> silence.lastPictureAtSeconds?.minus(first) } ?: 0.0,
    )

    val latencyMillis: Int? get() = liveness.smoothedLatencyMillis()?.roundToInt()

    fun pictureState(paused: Boolean): PictureState = when {
        !paused && streamRecord.decoderFailed -> PictureState.Failed(PictureFailure.DecoderFailed)
        else -> picture.state(paused, viaControlChannel = lanes.delivery.transport == VideoTransportKind.CONTROL)
    }

    fun notePictureEnabled(enabled: Boolean) = picture.notePaused(!enabled)

    private fun requestKeyframe() {
        commands.send(SetVideoEnabled(false))?.let(writer::enqueue)
        commands.send(SetVideoEnabled(true))?.let(writer::enqueue)
    }

    val picturesDelivered: Long get() = pictureCount.get()

    val videoCounters: VideoCounters get() = VideoCounters(picturesDelivered, streamRecord.pictureBytes)

    val lastAnswerAtSeconds: Double? get() = liveness.lastPongAtSeconds

    fun controlStalled(): Boolean = silence.isStalled()

    private fun judgeSilence(ended: CompletableDeferred<LinkEnd>) {
        when (silence.check(backgrounded)) {
            SilenceWatch.Outcome.Healthy -> Unit
            SilenceWatch.Outcome.Quiet -> if (!direct.isMovingToRelay) ended.complete(LinkEnd.Lost(LostLink.Silent))
            SilenceWatch.Outcome.MoveUnanswered -> {
                mark("the computer never answered after the connection moved, replacing it")
                ended.complete(LinkEnd.Lost(LostLink.Silent))
            }
        }
    }

    private fun askForMissingDescription(ended: CompletableDeferred<LinkEnd>) {
        val applies = !picture.isPausedOnPurpose && !backgrounded
        descriptionAsk.tick(streamRecord.config != null, picturesArrive = firstPictureAtSeconds != null, applies, picture.hasLane)?.let(ended::complete)
    }

    private fun escalatePicture(ended: CompletableDeferred<LinkEnd>) {
        when (picture.takeEscalation(isDescribed = streamRecord.config != null)) {
            PictureEscalation.NONE -> Unit
            PictureEscalation.KEYFRAME -> mark("no picture yet, asking the computer for a keyframe").also { requestKeyframe() }
            PictureEscalation.REOPEN -> mark("still no picture, reopening it").also { reopenPicture(automatic = true) }
            PictureEscalation.RECONNECT -> mark("still no picture, replacing the connection").also { ended.complete(LinkEnd.Lost(LostLink.NoPicture)) }
        }
    }

    /** Reopens the picture. A relayed session has no lane of its own, so pausing and resuming makes the host send a keyframe. */
    fun retryPicture() = reopenPicture(automatic = false)

    private fun reopenPicture(automatic: Boolean) {
        if (route.path == SessionRecord.Path.RELAY || route.quic) {
            commands.send(SetVideoEnabled(false))?.let(writer::enqueue)
            commands.send(SetVideoEnabled(true))?.let(writer::enqueue)
        }
        picture.restart(automatic)
    }

    /**
     * Tells the host the phone left or returned to the foreground. [probeNow] pings the host at once (see [ReturnProbe]); the
     * silence counted from the return then ends the link after the foreground limit.
     */
    fun reportBackground(background: Boolean, probeNow: Boolean = false) {
        if (backgrounded && !background) liveness.resetSilence()
        if (probeNow) writer.enqueue(liveness.nextPing())
        backgrounded = background
        val payload = WireJson.encodeToString(ClientStatePayload.serializer(), ClientStatePayload(background))
        writer.enqueue(Frame(MessageKind.ClientState, payload.toByteArray(Charsets.UTF_8)))
    }

    fun enqueue(frame: Frame) = writer.enqueue(frame)

    /** Starts the link's loops in this scope. [ended] completes with the reason the link stopped. */
    fun CoroutineScope.serve(ended: CompletableDeferred<LinkEnd>, onTick: () -> Unit) {
        applyQuality(quality, ceiling, powerSaving)
        picture.start(this)
        launchLinkTask(ended, note) {
            if (route.path == SessionRecord.Path.RELAY && !route.quic) {
                for (event in lanes.start().asEvents()) applyEvent(event, ended)
            }
            for (frame in frames) {
                for (event in router.route(frame)) applyEvent(event, ended)
            }
        }
        route.datagrams?.let { datagrams ->
            launchLinkTask(ended, note) {
                datagrams.received.collect { datagram ->
                    tally.addReceived(datagram.bytes.size)
                    if (datagram.source == route.videoPeer) {
                        val outcome = lanes.onDatagram(datagram.bytes)
                        for (event in outcome.outputs.asEvents()) applyEvent(event, ended)
                    } else {
                        direct.onForeignDatagram(datagram.source, datagram.bytes)
                    }
                }
            }
        }
        with(direct) { serve(ended, note, clock) }
        launchLinkTask(ended, note) {
            every(COMMAND_INTERVAL) {
                if (keyframeWanted.getAndSet(false)) commands.offer(RequestKeyframe)
                commands.drain().forEach(writer::enqueue)
            }
        }
        launchLinkTask(ended, note) { every(PING_INTERVAL) { sendPings() } }
        LanKeepAlive.interval(route.quic, route.path)?.let { interval ->
            launchLinkTask(ended, note) { every(interval) { route.transport.keepAlive() } }
        }
        launchLinkTask(ended, note) {
            every(LANE_INTERVAL) {
                // QUIC has no second lane to watch or fall back from.
                if (!route.quic) for (event in lanes.tick(clock.monotonicSeconds()).asEvents()) applyEvent(event, ended)
                steerAutomatic()
                askForMissingDescription(ended)
                escalatePicture(ended)
                judgeSilence(ended)
                onTick()
            }
        }
    }

    fun applyQuality(choice: QualityChoice, ceiling: QualityTier, powerSaving: Boolean) = steering.apply(choice, ceiling, powerSaving)

    private fun steerAutomatic() {
        if (lanes.delivery.transport == VideoTransportKind.CONTROL) return
        steering.steer(liveness.smoothedLatencyMillis())
    }

    private suspend fun applyEvent(event: SessionEvent, ended: CompletableDeferred<LinkEnd>) {
        when (event) {
            is SessionEvent.Send -> writer.enqueue(event.frame)
            is SessionEvent.Offer -> commands.offer(event.command)
            is SessionEvent.Datagram -> route.datagrams?.let {
                it.send(event.bytes, event.destination)
                tally.addSent(event.bytes.size)
            }
            is SessionEvent.Finish -> ended.complete(event.end)
            is SessionEvent.HostAddresses -> {
                onHostAddresses(event.addresses)
                direct.announced(event.addresses)
            }
            is SessionEvent.HostWallpaper -> onWallpaper(event.jpeg)
            else -> reports.apply(event)
        }
    }

    /** The control ping, and over QUIC the same question as a datagram: together they tell a stuck stream from a dead route. */
    private fun sendPings() {
        val ping = liveness.nextPing()
        writer.enqueue(ping)
        if (route.quic && hello.answersPathPings == true) writer.enqueue(Frame(MessageKind.PathPing, ping.payload))
    }

    private suspend fun every(interval: Duration, step: suspend () -> Unit) {
        while (true) {
            delay(interval)
            step()
        }
    }

    private companion object {
        val COMMAND_INTERVAL = 16.milliseconds
        val LANE_INTERVAL = 250.milliseconds
        val PING_INTERVAL = LivenessMonitor.PING_INTERVAL_SECONDS.seconds
    }
}
