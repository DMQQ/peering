package pl.dmq.peering.session.connection

import kotlinx.serialization.encodeToString
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.PingPayload
import pl.dmq.peering.wire.WireJson

/**
 * Keeps the control connection honest: each ping is numbered, each pong is timed against its own ping, and the time
 * since the last pong says whether the connection has gone silent. The baseline is the moment the monitor was made,
 * so a host that never answers the first ping is still judged. The ping, pong, latency and reset calls come from several
 * threads (the ping timer, the reader, the controller and the QUIC link), so each takes the monitor's lock.
 */
class LivenessMonitor(private val clock: Clock) {
    private val ledger = PingLedger()
    private val recentRoundTripsMillis = ArrayDeque<Double>()
    @Volatile private var lastReplyAtSeconds: Double = clock.monotonicSeconds()

    /** When a pong last arrived, or null before the first one: [ControlSilence] judges a session never answered by a different rule. */
    @Volatile
    var lastPongAtSeconds: Double? = null
        private set

    /** When the host last answered a datagram path ping, which proves the route works while a stuck control stream cannot be told apart from it; null before. */
    @Volatile
    var lastPathPongAtSeconds: Double? = null
        private set

    fun onPathPong() {
        lastPathPongAtSeconds = clock.monotonicSeconds()
    }

    /** When silence last started counting afresh, after the phone was away or the app was frozen; null before. */
    @Volatile
    var restartedAtSeconds: Double? = null
        private set

    @Synchronized
    fun nextPing(): Frame {
        val ping = ledger.record(clock.monotonicSeconds())
        val payload = WireJson.encodeToString(PingPayload.serializer(), PingPayload(ping.sequence))
        return Frame(MessageKind.Ping, payload.toByteArray(Charsets.UTF_8))
    }

    /**
     * Returns the round trip in milliseconds when the pong answers a ping still in flight, and null otherwise. Any pong
     * counts as proof the connection is alive, even one that is late or unknown.
     */
    @Synchronized
    fun onPong(frame: Frame): Double? {
        if (frame.kind != MessageKind.Pong) return null
        val now = clock.monotonicSeconds()
        lastReplyAtSeconds = now
        lastPongAtSeconds = now

        val sequence = HandshakeFrames.decode(frame, PingPayload.serializer())?.sequence
        val ping = ledger.answered(sequence) ?: return null
        val roundTripMillis = (now - ping.sentAtSeconds) * MILLIS_PER_SECOND
        recentRoundTripsMillis.addLast(roundTripMillis)
        if (recentRoundTripsMillis.size > SAMPLE_COUNT) recentRoundTripsMillis.removeFirst()
        return roundTripMillis
    }

    /** The median of the last eight round trips, or null before the first. A median keeps one stalled ping from dominating. */
    @Synchronized
    fun smoothedLatencyMillis(): Double? {
        if (recentRoundTripsMillis.isEmpty()) return null
        val sorted = recentRoundTripsMillis.sorted()
        val middle = sorted.size / 2
        return if (sorted.size % 2 == 1) sorted[middle] else (sorted[middle - 1] + sorted[middle]) / 2
    }

    /** Counts the silence from now, for a phone that was away and could not have heard anything. */
    @Synchronized
    fun resetSilence() {
        lastReplyAtSeconds = clock.monotonicSeconds()
        restartedAtSeconds = lastReplyAtSeconds
    }

    fun silenceSeconds(nowSeconds: Double): Double = nowSeconds - lastReplyAtSeconds

    fun isSilent(nowSeconds: Double, limitSeconds: Double): Boolean = silenceSeconds(nowSeconds) > limitSeconds

    companion object {
        const val PING_INTERVAL_SECONDS = 1.0

        private const val SAMPLE_COUNT = 8
        private const val MILLIS_PER_SECOND = 1000.0
    }
}
