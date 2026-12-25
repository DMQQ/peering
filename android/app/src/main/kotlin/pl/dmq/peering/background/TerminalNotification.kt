package pl.dmq.peering.background

import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import pl.dmq.peering.MainActivity
import pl.dmq.peering.R
import pl.dmq.peering.session.notices.TerminalCard
import pl.dmq.peering.widget.WidgetLink

/** The open SSH shells: the server's name, whether they are up with a clock, and End. */
internal object TerminalNotification {
    private const val CONNECTING_STALE_MILLIS = 45_000L

    fun build(context: Context, card: TerminalCard): Notification {
        val phase = context.getString(if (card.startedAtMillis == null) R.string.terminal_card_connecting else R.string.widget_mac_connected)
        val status = if (card.shellCount > 1) context.getString(R.string.terminal_card_shells, phase, card.shellCount) else phase
        val end = if (card.shellCount > 1) R.string.terminal_card_end_all else R.string.session_card_end
        val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val builder = NotificationCompat.Builder(context, NoticeChannels.SESSION)
            .setSmallIcon(R.drawable.ic_widget_terminal)
            .setContentTitle(card.serverName)
            .setContentText(status)
            .setContentIntent(PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE))
            .addAction(0, context.getString(end), OpenIntents.asking(context, WidgetLink.endShells()))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setShowWhen(card.startedAtMillis != null)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_LOW)
        val startedAt = card.startedAtMillis
        if (startedAt == null) builder.setTimeoutAfter(CONNECTING_STALE_MILLIS) else builder.setWhen(startedAt).setUsesChronometer(true)
        return builder.build()
    }
}
