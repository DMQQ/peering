package pl.dmq.peering.background

import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import androidx.core.app.NotificationCompat
import pl.dmq.peering.R
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.notices.SessionCard
import pl.dmq.peering.widget.MacBitmaps
import pl.dmq.peering.widget.WidgetLink

/**
 * The session card in the system's layout: the computer's name, how the session stands with its clock, what runs on
 * it, End or Restore, and the computer's wallpaper.
 */
internal object SessionNotification {
    private const val WORK_ROWS = 2
    private const val WALLPAPER_PIXELS = 240

    fun build(context: Context, card: SessionCard, staleAfterMillis: Long? = null): Notification {
        val status = status(context, card)
        val lines = listOf(status) + workLines(context, card.work)
        val builder = NotificationCompat.Builder(context, NoticeChannels.SESSION)
            .setSmallIcon(R.drawable.ic_widget_computer)
            .setContentTitle(card.hostName ?: context.getString(R.string.app_name))
            .setContentText(status)
            .setStyle(NotificationCompat.BigTextStyle().bigText(lines.joinToString("\n")))
            .setLargeIcon(MacBitmaps.wallpaper(context, card.hostId, WALLPAPER_PIXELS))
            .setContentIntent(OpenIntents.session(context, card.hostId))
            .setOngoing(!card.isLost)
            .setOnlyAlertOnce(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        val startedAt = card.startedAtMillis.takeUnless { card.isLost }
        builder.setShowWhen(startedAt != null)
        if (startedAt != null) builder.setWhen(startedAt).setUsesChronometer(true)
        staleAfterMillis?.let(builder::setTimeoutAfter)
        val (title, action) = action(context, card)
        return builder.addAction(0, title, action).build()
    }

    private fun action(context: Context, card: SessionCard): Pair<String, PendingIntent> =
        if (card.isLost) {
            context.getString(R.string.session_card_restore) to OpenIntents.session(context, card.hostId)
        } else {
            context.getString(R.string.session_card_end) to OpenIntents.asking(context, WidgetLink.disconnect())
        }

    private fun status(context: Context, card: SessionCard): String {
        val phase = context.getString(statusRes(card))
        return if (card.sessionCount > 1) context.getString(R.string.session_card_macs, phase, card.sessionCount) else phase
    }

    private fun statusRes(card: SessionCard): Int = when (card.phase) {
        SessionCard.Phase.Pending -> R.string.session_card_waiting
        SessionCard.Phase.Active -> when (card.path) {
            SessionRecord.Path.LAN -> R.string.session_card_lan
            SessionRecord.Path.RELAY -> R.string.session_card_relay
            SessionRecord.Path.DIRECT -> R.string.session_card_direct
            null -> R.string.widget_mac_connected
        }
        SessionCard.Phase.Reconnecting -> when (card.path) {
            SessionRecord.Path.LAN -> R.string.session_card_reconnecting_lan
            SessionRecord.Path.RELAY -> R.string.session_card_reconnecting_relay
            SessionRecord.Path.DIRECT -> R.string.session_card_reconnecting_direct
            null -> R.string.session_card_reconnecting
        }
        SessionCard.Phase.Dropped -> R.string.session_card_dropped
        SessionCard.Phase.Paused -> R.string.session_card_paused
    }

    /** The word only where it is the point: waiting on the person, or failed. */
    private fun workLines(context: Context, work: List<SessionCard.Work>): List<String> {
        val shown = work.take(WORK_ROWS).map { item ->
            val name = item.name.ifEmpty { context.getString(R.string.widget_agent_fallback_name) }
            val note = when (item.state) {
                SessionCard.WorkState.Waiting -> context.getString(R.string.session_card_work_waiting)
                SessionCard.WorkState.Failed -> context.getString(R.string.widget_routine_failed)
                SessionCard.WorkState.Live -> item.detail
            }
            if (note == null) name else "$name · $note"
        }
        val more = work.size - shown.size
        return if (more > 0) shown + context.getString(R.string.session_card_more, more) else shown
    }
}
