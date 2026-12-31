package pl.dmq.peering.widget

import android.content.Context
import pl.dmq.peering.DebugLog
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.conflate
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import androidx.glance.appwidget.updateAll
import pl.dmq.peering.feature.settings.TrustedHost
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.session.hosts.HostPicture
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.relay.RelayAnswers
import pl.dmq.peering.ui.wiring.ActiveSession

/** What the app knows that the widgets draw. */
internal class WidgetSources(
    val trusted: Flow<List<TrustedHost>>,
    val connectedHostId: Flow<String?>,
    val relay: Flow<RelayAnswers>,
    val active: Flow<ActiveSession?>,
    val open: Flow<List<ActiveSession>>,
    val lastConnected: Flow<Map<String, Long>>,
    val pictures: Flow<Map<String, HostPicture>>,
)

/**
 * Writes what the widgets show and tells them to redraw. Throttled to one write a second: a streaming reply changes the
 * transcript many times a second, and a widget update is not free.
 */
class WidgetPublisher internal constructor(
    context: Context,
    private val scope: CoroutineScope,
    private val clock: Clock,
) {
    private val appContext = context.applicationContext
    private val store = WidgetStore(appContext)
    private val book = AgentSnapshotBook()
    private val seenBusy = mutableSetOf<String>()

    @OptIn(ExperimentalCoroutinesApi::class)
    internal fun start(sources: WidgetSources) {
        clearConnected()
        publishMacs(sources)
        val active = sources.active
        scope.publishRoutines(active)
        scope.launch {
            active
                .flatMapLatest { session -> session?.let { chatsOf(it) } ?: flowOf(null) }
                .map { open -> merge(open) }
                .distinctUntilChanged { old, new -> old.map(::withoutClock) == new.map(::withoutClock) }
                .throttled()
                .collectSurvivingFailures(onFailure = ::logFailure) { chats ->
                    store.write(AgentsSnapshot(chats, publishedAtSeconds = clock.unixSeconds()))
                    redrawMacs()
                    refresh {
                        AgentsWidget().updateAll(appContext)
                        WaitingWidget().updateAll(appContext)
                    }
                }
        }
    }

    /** Reports are kept by host and start from the stored ones, so a launch does not forget that a Mac was locked. */
    private fun publishMacs(sources: WidgetSources) {
        val known = MutableStateFlow(store.quickConnect().computers.associateBy { it.id })
        scope.launch {
            macReports(sources.open, sources.relay).collect { reports -> known.update { apply(it, reports) } }
        }
        val presence = combine(sources.connectedHostId, sources.open) { connected, open ->
            QuickConnectSnapshot(
                connectedId = connected,
                openIds = open.mapNotNull { it.target.hostId }.toSet(),
            )
        }
        scope.launch {
            combine(sources.trusted, sources.lastConnected, known, presence, sources.pictures) { hosts, lastConnected, reported, now, pictures ->
                val computers = hosts.map { host ->
                    val report = reported[host.id]
                    KnownComputer(host.id, host.name.orEmpty(), lastConnected[host.id], report?.reported, report?.reportedAtMillis, pictures[host.id]?.shown ?: ComputerFrame.MacBook)
                }
                WidgetLimits.bounded(now.copy(computers = MacReport.ordered(computers)))
            }
                .distinctUntilChanged()
                .throttled()
                .collectSurvivingFailures(onFailure = ::logFailure) { snapshot ->
                    store.write(snapshot)
                    redrawMacs()
                }
        }
    }

    private fun apply(known: Map<String, KnownComputer>, reports: MacReports): Map<String, KnownComputer> {
        val next = known.toMutableMap()
        for ((hostId, incoming) in reports.states) {
            val mac = next[hostId] ?: KnownComputer(hostId, "")
            val state = MacReport.merge(mac.reported, incoming, reports.source) ?: continue
            next[hostId] = mac.copy(reported = state, reportedAtMillis = clock.unixSeconds() * MILLIS_PER_SECOND)
        }
        return next
    }

    /** The routines shown are those of the computer used last. */
    suspend fun clearRoutines() {
        store.write(RoutinesSnapshot())
        refresh { RoutinesWidget().updateAll(appContext) }
    }

    suspend fun redrawMacs() = refresh {
        QuickConnectWidget().updateAll(appContext)
        MacStatusWidget().updateAll(appContext)
    }

    @OptIn(ExperimentalCoroutinesApi::class)
    private fun CoroutineScope.publishRoutines(active: Flow<ActiveSession?>) = launch {
        active
            .flatMapLatest { session -> session?.controller?.agentChat?.routines ?: flowOf(null) }
            .map { routines -> routines?.let(RoutineEntries::from) }
            .distinctUntilChanged()
            .throttled()
            .collectSurvivingFailures(onFailure = ::logFailure) { entries ->
                if (entries == null) return@collectSurvivingFailures
                store.write(RoutinesSnapshot(entries))
                refresh { RoutinesWidget().updateAll(appContext) }
            }
    }

    /** A snapshot from a previous process still names the computer that process was connected to. */
    private fun clearConnected() {
        try {
            val last = store.quickConnect()
            if (last.connectedId != null || last.openIds.isNotEmpty()) store.write(last.copy(connectedId = null, openIds = emptySet()))
        } catch (failure: RuntimeException) {
            logFailure(failure)
        }
    }

    private fun logFailure(failure: Exception) {
        DebugLog.w(TAG, { "widget publishing failed" }, failure)
    }

    private fun merge(open: Pair<String, List<AgentChatSession>>?): List<AgentChatEntry> {
        if (open == null) {
            book.prune(emptySet())
        } else {
            book.update(open.first, AgentChatEntries.from(open.first.takeUnless { it == NO_HOST }, open.second, clock.unixSeconds(), seenBusy))
        }
        return book.merged()
    }

    @OptIn(ExperimentalCoroutinesApi::class)
    private fun chatsOf(session: ActiveSession): Flow<Pair<String, List<AgentChatSession>>?> {
        val hostKey = session.target.hostId ?: NO_HOST
        return session.controller.state.map { it.phase }.distinctUntilChanged().flatMapLatest {
            val chat = session.controller.agentChat
            chat?.state?.map { hostKey to it.sessions } ?: flowOf(hostKey to emptyList())
        }
    }

    private fun withoutClock(entry: AgentChatEntry) = entry.copy(updatedAtSeconds = 0)

    private fun <T> Flow<T>.throttled(): Flow<T> {
        val source = conflate()
        return flow {
            source.collect { value ->
                emit(value)
                delay(MINIMUM_GAP_MILLIS)
            }
        }
    }

    private suspend fun refresh(update: suspend () -> Unit) {
        try {
            update()
        } catch (failure: CancellationException) {
            throw failure
        } catch (failure: Exception) {
            DebugLog.w(TAG, { "widget update failed" }, failure)
        }
    }

    private companion object {
        const val TAG = "WidgetPublisher"
        const val NO_HOST = ""
        const val MINIMUM_GAP_MILLIS = 1_000L
        const val MILLIS_PER_SECOND = 1_000L
    }
}
