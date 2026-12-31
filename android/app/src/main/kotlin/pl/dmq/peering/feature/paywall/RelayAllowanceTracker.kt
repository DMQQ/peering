package pl.dmq.peering.feature.paywall

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.launch
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.relay.RelayAllowance as RelayWindow
import pl.dmq.peering.session.relay.PlanStanding
import pl.dmq.peering.session.relay.RelayRemainingReport
import pl.dmq.peering.session.relay.RelaySpan

/**
 * The relay time left today, for the paywall and the session overlay. The figure is the session layer's own rule
 * ([RelayWindow]): the relay's count when it has given one this window, else the phone's sum of relayed stretches. The
 * record survives relaunches in [store].
 */
class RelayAllowanceTracker(
    private val store: RelayUsageStore,
    private val clock: Clock,
    plan: StateFlow<PlanStanding>,
    scope: CoroutineScope,
) {
    @Volatile private var record = store.load()
    @Volatile private var liveSince: Double? = null
    @Volatile private var standing = plan.value

    private val mutableAllowance = MutableStateFlow(current())
    val allowance: StateFlow<RelayAllowance> = mutableAllowance.asStateFlow()

    init {
        scope.launch {
            plan.collect {
                standing = it
                refresh()
            }
        }
        scope.launch {
            while (true) {
                delay(REFRESH_MILLIS)
                refresh()
            }
        }
    }

    /** Counts the time while [relayActive] is true: a stretch that ends is kept, and the figure moves while it runs. */
    suspend fun trackSessions(relayActive: Flow<Boolean>) {
        relayActive.collect { relayChanged(it) }
    }

    internal fun relayChanged(active: Boolean) {
        val now = now()
        synchronized(this) {
            val since = liveSince
            when {
                active && since == null -> liveSince = now
                !active && since != null -> {
                    liveSince = null
                    replaceRecord(record.copy(spans = prune(record.spans + RelaySpan(since, now), now)))
                }
            }
        }
        refresh()
    }

    /** The relay answered that the allowance is spent: the window is taken, whatever this phone counted. */
    fun relayRefusedQuota() = relayReportedRemaining(0)

    /** The relay said how much is left in the window, which is truer than what this phone counted. */
    fun relayReportedRemaining(seconds: Long) {
        synchronized(this) { replaceRecord(record.copy(report = RelayRemainingReport(seconds.toDouble(), now()))) }
        refresh()
    }

    internal fun currentRecord(): RelayUsageRecord = record

    /** Publishes the figure as of now, so a window that has just turned over shows as unused. */
    fun refresh() {
        mutableAllowance.value = current()
    }

    /** Keeps and stores the record under the lock, so two writers can never leave the older one stored. The store only queues the write. */
    private fun replaceRecord(next: RelayUsageRecord) {
        record = next
        store.save(next)
    }

    private fun current(): RelayAllowance {
        val now = now()
        val live = liveSince?.let { listOf(RelaySpan(it, now)) }.orEmpty()
        val remaining = RelayWindow.secondsRemaining(
            allowanceSeconds = if (standing.isRelayLimited) FREE_DAILY_RELAY_SECONDS.toDouble() else null,
            report = record.report,
            finishedRelaySpans = record.spans,
            liveRelaySpans = live,
            nowSeconds = now,
        )
        return RelayAllowance(usedSeconds = (FREE_DAILY_RELAY_SECONDS - (remaining?.toLong() ?: FREE_DAILY_RELAY_SECONDS)).coerceAtLeast(0L), isMetered = remaining != null)
    }

    /** Stretches older than the window can never count again. */
    private fun prune(spans: List<RelaySpan>, now: Double): List<RelaySpan> {
        val start = RelayWindow.windowStart(RelayWindow.windowNumber(now))
        return spans.filter { it.endSeconds >= start }
    }

    private fun now(): Double = clock.unixSeconds().toDouble()

    private companion object {
        const val REFRESH_MILLIS = 10_000L
    }
}
