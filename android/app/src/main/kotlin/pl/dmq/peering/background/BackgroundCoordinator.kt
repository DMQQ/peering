package pl.dmq.peering.background

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import pl.dmq.peering.feature.settings.DevicePrefs
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.notices.AgentCard
import pl.dmq.peering.session.notices.AgentCardTracker
import pl.dmq.peering.session.notices.BackgroundNotices
import pl.dmq.peering.session.notices.NoticeAction
import pl.dmq.peering.session.notices.NoticeInputs
import pl.dmq.peering.session.notices.NoticeSources
import pl.dmq.peering.session.notices.SessionCard
import pl.dmq.peering.session.notices.SessionCardInput
import pl.dmq.peering.session.notices.SessionWork

/** The foreground service, as far as the card publisher needs it. */
internal interface KeepAliveHost {
    /** Starts the service or refreshes its notification. False when Android refused. */
    fun run(card: SessionCard): Boolean

    fun stop()
}

/**
 * Joins the session, the settings and whether the app is on screen into the two things the background story does: keep
 * the process alive behind the ongoing notification, and post or retract the notices, and keep the session and agent cards current.
 */
internal class BackgroundCoordinator(
    private val live: Flow<LiveSession?>,
    private val prefs: Flow<DevicePrefs>,
    private val away: Flow<Boolean>,
    keepAlive: KeepAliveHost,
    private val sink: NoticeSink,
    nowMillis: () -> Long,
    private val onSessionStarted: (notificationsEnabled: Boolean) -> Unit,
) {
    private val notices = BackgroundNotices()
    private val agentCards = AgentCardTracker()
    private var agentCard: AgentCard? = null
    private val card = SessionCardPublisher(keepAlive, sink, nowMillis)
    private var hostName: String? = null
    private var hadSession = false

    fun start(scope: CoroutineScope) {
        sink.removeAgentCard()
        sink.removeSession()
        scope.launch {
            combine(live, prefs, away) { session, prefs, away -> Triple(session, prefs, away) }
                .collect { (session, prefs, away) -> apply(session, prefs, away) }
        }
    }

    internal fun apply(session: LiveSession?, prefs: DevicePrefs, away: Boolean) {
        noteSession(session, prefs)
        card.update(session?.let(::cardInput), prefs.keepsSessionInBackground, away)
        val inputs = session?.takeIf { away && prefs.notifies }?.let { inputs(it, away = true) }
        for (action in notices.plan(inputs)) {
            when (action) {
                is NoticeAction.Post -> sink.post(action.notice)
                is NoticeAction.Retract -> sink.retract(action.keys)
            }
        }
        syncAgentCard(session?.takeIf { prefs.notifies })
    }

    private fun syncAgentCard(session: LiveSession?) {
        val next = session?.let { agentCards.next(it.chats?.sessions.orEmpty(), it.hostId) }
        if (next == agentCard) return
        agentCard = next
        if (next == null) sink.removeAgentCard() else sink.showAgentCard(next)
    }

    private fun noteSession(session: LiveSession?, prefs: DevicePrefs) {
        val phase = session?.phase
        if (phase is SessionPhase.Ready) hostName = phase.hostName
        if (session == null) hostName = null
        if (session != null && !hadSession) onSessionStarted(prefs.notifies)
        hadSession = session != null
    }

    private fun cardInput(session: LiveSession) = SessionCardInput(
        phase = session.phase,
        hostId = session.hostId,
        hostName = session.name ?: hostName,
        sessionCount = session.openCount,
        work = SessionWork.of(session.chats?.sessions.orEmpty(), session.terminals?.tabs.orEmpty()),
    )

    private fun inputs(session: LiveSession, away: Boolean) = NoticeInputs(
        away = away,
        enabled = true,
        hostName = hostName,
        hostID = session.hostId,
        chats = NoticeSources.chats(session.chats),
        terminals = NoticeSources.terminals(session.terminals),
    )
}
