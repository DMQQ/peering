package pl.dmq.peering.background

import android.content.Context
import androidx.core.app.NotificationManagerCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import pl.dmq.peering.DebugLog
import pl.dmq.peering.session.notices.TerminalCard
import pl.dmq.peering.session.notices.TerminalCardShell
import pl.dmq.peering.session.notices.TerminalCardTracker
import pl.dmq.peering.ssh.session.LiveServer
import pl.dmq.peering.ssh.session.SshPhase

/** Keeps the shells' notification in step with the open SSH servers. */
internal class ShellCards(private val context: Context, private val scope: CoroutineScope) {
    private val manager = NotificationManagerCompat.from(context)
    private val tracker = TerminalCardTracker(System::currentTimeMillis)

    /** Takes down the one a process that died left behind. */
    fun clear() = manager.cancel(KEY, NoticePoster.NOTICE_ID)

    fun follow(servers: Flow<List<LiveServer>>) {
        scope.launch {
            shells(servers).map(tracker::next).distinctUntilChanged().collect(::show)
        }
    }

    @OptIn(ExperimentalCoroutinesApi::class)
    private fun shells(servers: Flow<List<LiveServer>>): Flow<List<TerminalCardShell>> = servers.flatMapLatest { live ->
        if (live.isEmpty()) return@flatMapLatest flowOf(emptyList())
        combine(live.map { server -> server.session.phase.map { server to it } }) { phases ->
            phases.filter { (_, phase) -> phase !is SshPhase.Ended }.map { (server, phase) ->
                TerminalCardShell(server.id, server.host.displayName, phase == SshPhase.Live)
            }
        }
    }

    private fun show(card: TerminalCard?) {
        if (card == null) return clear()
        if (!manager.areNotificationsEnabled()) return
        try {
            manager.notify(KEY, NoticePoster.NOTICE_ID, TerminalNotification.build(context, card))
        } catch (denied: SecurityException) {
            DebugLog.w("PeeringNotices", { "the notification permission was withdrawn before posting" }, denied)
        }
    }

    private companion object {
        const val KEY = "terminal-card"
    }
}
