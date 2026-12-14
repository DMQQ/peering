package pl.dmq.peering.session.controller

import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.ReceiveChannel
import kotlinx.coroutines.delay
import pl.dmq.peering.session.agent.AgentChat
import pl.dmq.peering.session.clipboard.ClipboardContent
import pl.dmq.peering.session.clipboard.ClipboardDirection
import pl.dmq.peering.session.clipboard.ClipboardHistory
import pl.dmq.peering.session.clipboard.ClipboardImageFrames
import pl.dmq.peering.session.clipboard.ClipboardPush
import pl.dmq.peering.session.connection.CarryOverPolicy
import pl.dmq.peering.session.connection.ControlSilence
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.connection.SessionCommands
import pl.dmq.peering.session.files.FileBrowser
import pl.dmq.peering.session.files.FileOfferInbox
import pl.dmq.peering.session.preview.PreviewProxyClient
import pl.dmq.peering.session.terminal.TerminalSessions
import pl.dmq.peering.session.history.ByteTally
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.ports.VideoSink
import pl.dmq.peering.session.relay.DirectPathState
import pl.dmq.peering.session.relay.RelayConnect
import pl.dmq.peering.session.video.LanVideoLane
import pl.dmq.peering.session.video.SourceSelection
import pl.dmq.peering.session.video.VideoConfigWatch
import pl.dmq.peering.session.video.VideoLanes
import pl.dmq.peering.wire.AutoQualityPolicy
import pl.dmq.peering.wire.ClientStatePayload
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.RequestKeyframe
import pl.dmq.peering.wire.WireJson
import pl.dmq.peering.wire.ServerHello
import pl.dmq.peering.wire.QualityTier
import pl.dmq.peering.wire.SetStreamQuality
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
) {
    private val liveness = LivenessMonitor(clock)
    private val configWatch = VideoConfigWatch()
    private val foregroundSilence = ControlSilence(SilencePolicy.limitSeconds(backgrounded = false))
    private val backgroundSilence = ControlSilence(SilencePolicy.limitSeconds(backgrounded = true))
    private var previousCheckAtSeconds: Double? = null
    private var movedAtSeconds: Double? = null
    @Volatile
    private var lastPictureAtSeconds: Double? = null
    private val pictureCount = AtomicLong()
    private val readyAtSeconds = clock.monotonicSeconds()
    val commands = SessionCommands(hello)
    private var firstPictureMarked = false
    private val seen: () -> Unit = {
        if (!firstPictureMarked) {
            firstPictureMarked = true
            mark("first picture frame reached the decoder")
        }
        // Told once per picture that starts, not per frame: publishing copies the whole session state, and the tick publishes the rest within a quarter of a second.
        val first = !picture.hasSeenPicture
        lastPictureAtSeconds = clock.monotonicSeconds()
        pictureCount.incrementAndGet()
        noteSeen()
        if (first) onPicture()
    }
    /** Set from the decoder's thread and read by the command tick, which owns [commands]. */
    private val keyframeWanted = AtomicBoolean(false)
    private val streamRecord = StreamRecord(sink).also { it.onNeedsKeyframe = { keyframeWanted.set(true) } }
    private val lanes = VideoLanes(PictureSink(streamRecord, onPicture = seen), clock, route.videoPeer, route.videoToken)
    private val router = FrameRouter(liveness, commands, lanes, selection, agent, files, terminals, preview, acceptsFileOffers)
    private val picture: PictureWatch = PictureWatch(
        clock,
        lane = route.path.takeIf { it == SessionRecord.Path.LAN && !route.quic }?.let {
            LanVideoLane(videoConnector, route.videoPeer, lanPeerKey, PictureSink(streamRecord, selection::onVideoConfig, seen), tally, mark)
        },
    )
    private var automatic: AutoQualityPolicy? = null
    private var fpsCapped = false
    private var backgrounded = false
    private val direct: DirectPathRunner? = route.datagrams?.let { datagrams ->
        relay?.let { DirectPathRunner(lanes, datagrams, it, route.videoToken) }
    }

    private fun noteSeen() = picture.noteSeen()

    /** The route the picture is on: [SessionRecord.Path.DIRECT] once the Mac's own address has authenticated. */
    val path: SessionRecord.Path
        get() = if (direct?.prober?.state is DirectPathState.Open) SessionRecord.Path.DIRECT else route.path

    /** How the direct path attempt stands, or null when this link makes none. */
    val directPathState: DirectPathState? get() = direct?.prober?.state

    /** The stream the computer last configured, or null before it did. */
    val videoStream: VideoStreamConfig? get() = streamRecord.config

    /** The notice the host last set, or null when none stands. */
    var notice: String? = null
        private set

    /** The display a password prompt outside the picture is on, or null when none stands. */
    var passwordPromptDisplayId: Long? = null
        private set

    /** What the host last sent for a clipboard request, or null before one answered. */
    var hostClipboard: ClipboardContent? = null
        private set

    /** Where the computer last said its pointer is, or null before it said. The serial counts reports, so a repeat still registers. */
    var hostPointer: HostPointer? = null
        private set

    /** Whether the computer's focus is on a text field, or null before it said. */
    var hostTextFocus: HostTextFocus? = null
        private set

    /** What the focused field last held, or null before the computer said. */
    var hostField: HostField? = null
        private set

    /** The files the computer offered that the person has not answered. */
    val fileOffers = FileOfferInbox()

    private var clipboardFrameId = 0L

    /** Sends a picture to the computer's clipboard and keeps it in the history when it went. */
    fun sendClipboardImage(png: ByteArray): ClipboardPush {
        clipboardFrameId += 1
        return when (val built = ClipboardImageFrames.build(png, clipboardFrameId)) {
            is ClipboardImageFrames.Refused -> built.reason
            is ClipboardImageFrames.Ready -> {
                built.frames.forEach(writer::enqueue)
                clipboard.record(ClipboardContent.Image(png), ClipboardDirection.TO_COMPUTER)
                ClipboardPush.Sent
            }
        }
    }

    /** Asks the connection to follow the phone onto its new network; false when it cannot and the usual reconnect applies. */
    fun followNetwork(): Boolean = route.transport.followNetwork().also { followed ->
        if (followed) movedAtSeconds = clock.monotonicSeconds()
    }

    val latencyMillis: Int? get() = liveness.smoothedLatencyMillis()?.roundToInt()

    fun pictureState(paused: Boolean): PictureState = when {
        !paused && streamRecord.decoderFailed -> PictureState.Failed(PictureFailure.DecoderFailed)
        else -> picture.state(paused, viaControlChannel = lanes.delivery.transport == VideoTransportKind.CONTROL)
    }

    fun notePictureEnabled(enabled: Boolean) = picture.notePaused(!enabled)

    /** Pausing and resuming the video makes the host send a keyframe, which starts a stream that is open but showing nothing. */
    private fun requestKeyframe() {
        commands.send(SetVideoEnabled(false))?.let(writer::enqueue)
        commands.send(SetVideoEnabled(true))?.let(writer::enqueue)
    }

    /** Pictures delivered on this link so far. */
    val picturesDelivered: Long get() = pictureCount.get()

    /** When the host last answered a ping, or null before it did. */
    val lastAnswerAtSeconds: Double? get() = liveness.lastPongAtSeconds

    /** Whether the control channel has been quiet long enough that taps may be going nowhere, though a moving picture can hide a short gap. */
    fun controlStalled(): Boolean {
        val now = clock.monotonicSeconds()
        val reply = liveness.lastPongAtSeconds
        val restarted = liveness.restartedAtSeconds
        if (!foregroundSilence.isStalled(true, readyAtSeconds, reply, restarted, now)) return false
        val quietFor = now - listOfNotNull(reply ?: readyAtSeconds, restarted).max()
        val pictureRecent = lastPictureAtSeconds?.let { now - it < ControlSilence.STALL_AFTER_SECONDS } == true
        return ControlSilence.showsStall(routeAnswering = pictureRecent, quietFor = quietFor)
    }

    /** Ends the link when the control channel has been quiet past what pictures and a move in progress excuse. */
    private fun judgeSilence(ended: CompletableDeferred<LinkEnd>) {
        val now = clock.monotonicSeconds()
        val silence = if (backgrounded) backgroundSilence else foregroundSilence
        val verdict = silence.judge(
            isReady = true,
            readyAt = readyAtSeconds,
            lastReplyAt = liveness.lastPongAtSeconds,
            restartedAt = liveness.restartedAtSeconds,
            previousCheckAt = previousCheckAtSeconds,
            lastPictureAt = lastPictureAtSeconds,
            now = now,
        )
        previousCheckAtSeconds = now
        val moveUnanswered = CarryOverPolicy.moveWentUnanswered(
            movedAt = movedAtSeconds,
            restartedAt = liveness.restartedAtSeconds,
            lastReplyAt = liveness.lastPongAtSeconds,
            now = now,
            windowSeconds = CarryOverPolicy.answerWindowSeconds(ontoDirectPath = path == SessionRecord.Path.DIRECT),
        )
        if (moveUnanswered) {
            mark("the computer never answered after the connection moved, replacing it")
            ended.complete(LinkEnd.Lost)
            return
        }
        when (verdict) {
            ControlSilence.Verdict.Healthy -> Unit
            ControlSilence.Verdict.ResumedFromFreeze -> liveness.resetSilence()
            ControlSilence.Verdict.Expired -> ended.complete(LinkEnd.Lost)
        }
    }

    /** Pausing and resuming the picture makes the host describe the stream again, and every shipped host answers it. */
    private fun askForMissingDescription(ended: CompletableDeferred<LinkEnd>) {
        val applies = !picture.isPausedOnPurpose && !backgrounded
        val step = configWatch.advance(clock.monotonicSeconds(), readyAtSeconds, streamRecord.config != null, applies)
        when (step) {
            VideoConfigWatch.Step.Wait -> Unit
            VideoConfigWatch.Step.Ask -> {
                mark("no stream description since the session became ready, asking the computer to send the picture again")
                requestKeyframe()
            }
            // A lane that never opened is the lane's own failure, shown on the picture and retried by the person.
            VideoConfigWatch.Step.Redial -> if (!picture.hasLane) {
                mark("the computer never described the stream after being asked, replacing the connection")
                ended.complete(LinkEnd.Lost)
            }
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
                        direct?.onForeignDatagram(datagram.source, datagram.bytes)
                    }
                }
            }
        }
        direct?.let { runner ->
            launchLinkTask(ended, note) { every(PROBE_INTERVAL) { runner.tick(clock.monotonicSeconds()) } }
        }
        launchLinkTask(ended, note) {
            every(COMMAND_INTERVAL) {
                if (keyframeWanted.getAndSet(false)) commands.offer(RequestKeyframe)
                commands.drain().forEach(writer::enqueue)
            }
        }
        launchLinkTask(ended, note) { every(PING_INTERVAL) { writer.enqueue(liveness.nextPing()) } }
        launchLinkTask(ended, note) {
            every(LANE_INTERVAL) {
                // QUIC has no second lane to watch or fall back from.
                if (!route.quic) for (event in lanes.tick(clock.monotonicSeconds()).asEvents()) applyEvent(event, ended)
                steerAutomatic()
                askForMissingDescription(ended)
                when (picture.takeEscalation()) {
                    PictureEscalation.NONE -> Unit
                    PictureEscalation.KEYFRAME -> {
                        mark("no picture yet, asking the computer for a keyframe")
                        requestKeyframe()
                    }
                    PictureEscalation.REOPEN -> {
                        mark("still no picture, reopening it")
                        reopenPicture(automatic = true)
                    }
                    PictureEscalation.RECONNECT -> {
                        mark("still no picture, replacing the connection")
                        ended.complete(LinkEnd.Lost)
                    }
                }
                judgeSilence(ended)
                onTick()
            }
        }
    }

    /**
     * Holds the rate the user chose, or starts the policy that moves it, capped at [ceiling]. While [powerSaving] the
     * frame rate is capped as well, and once it ends the cap is lifted, since the computer keeps the last one it was given.
     */
    fun applyQuality(choice: QualityChoice, ceiling: QualityTier, powerSaving: Boolean) {
        val fps = PowerSaving.framesPerSecond(powerSaving, wasCapped = fpsCapped)
        fpsCapped = powerSaving
        when (choice) {
            QualityChoice.Automatic -> {
                val policy = AutoQualityPolicy(route.path.qualityPath(), ceiling)
                automatic = policy
                commands.offer(SetStreamQuality(fps = fps, bitrateKbps = policy.tier.kbps))
            }
            is QualityChoice.Fixed -> {
                automatic = null
                commands.offer(SetStreamQuality(fps = fps, bitrateKbps = minOf(choice.tier, ceiling).kbps))
            }
        }
    }

    /** The policy reads latency only: the decoder's dropped-frame count is not carried to this layer. */
    private fun steerAutomatic() {
        val policy = automatic ?: return
        if (lanes.delivery.transport == VideoTransportKind.CONTROL) return
        val latency = liveness.smoothedLatencyMillis() ?: return
        val tier = policy.observe(latency, newDroppedFrames = 0) ?: return
        commands.offer(SetStreamQuality(fps = 0, bitrateKbps = tier.kbps))
    }

    private suspend fun applyEvent(event: SessionEvent, ended: CompletableDeferred<LinkEnd>) {
        when (event) {
            is SessionEvent.Send -> writer.enqueue(event.frame)
            is SessionEvent.Offer -> commands.offer(event.command)
            is SessionEvent.Datagram -> route.datagrams?.let {
                it.send(event.bytes, event.destination)
                tally.addSent(event.bytes.size)
            }
            is SessionEvent.Notice -> notice = event.message
            is SessionEvent.HostPasswordPrompt -> passwordPromptDisplayId = event.displayId
            is SessionEvent.HostClipboard -> {
                hostClipboard = event.content
                clipboard.record(event.content, ClipboardDirection.FROM_COMPUTER)
            }
            is SessionEvent.HostPointerMoved ->
                hostPointer = HostPointer(event.point, (hostPointer?.serial ?: 0) + 1)
            is SessionEvent.HostTextFocus -> {
                hostTextFocus = HostTextFocus(event.focus.isEditable, (hostTextFocus?.serial ?: 0) + 1)
                hostField = null
            }
            is SessionEvent.HostFieldState ->
                hostField = HostField(event.state.clamped(), (hostField?.serial ?: 0) + 1)
            is SessionEvent.HostFileOffer -> fileOffers.add(event.offer)
            is SessionEvent.Finish -> ended.complete(event.end)
        }
    }

    private suspend fun every(interval: Duration, step: suspend () -> Unit) {
        while (true) {
            delay(interval)
            step()
        }
    }

    private companion object {
        fun SessionRecord.Path.qualityPath(): AutoQualityPolicy.Path = when (this) {
            SessionRecord.Path.LAN -> AutoQualityPolicy.Path.LAN
            SessionRecord.Path.RELAY -> AutoQualityPolicy.Path.RELAY
            SessionRecord.Path.DIRECT -> AutoQualityPolicy.Path.DIRECT
        }

        val COMMAND_INTERVAL = 16.milliseconds
        val PROBE_INTERVAL = 250.milliseconds
        val LANE_INTERVAL = 250.milliseconds
        val PING_INTERVAL = LivenessMonitor.PING_INTERVAL_SECONDS.seconds
    }
}
