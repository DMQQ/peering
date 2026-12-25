package pl.dmq.peering.background

import android.content.Context
import android.text.format.DateFormat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import java.util.Date
import pl.dmq.peering.DebugLog
import pl.dmq.peering.R
import pl.dmq.peering.session.agent.guard.AgentLimitWarning
import pl.dmq.peering.session.notices.NoticeChannel

/** One notification per threshold and window of the account's five-hour limit. */
internal object LimitWarningNotice {
    private const val APPLE_EPOCH_OFFSET_SECONDS = 978_307_200L

    fun title(context: Context, warning: AgentLimitWarning): String =
        context.getString(R.string.agents_limit_title, warning.percent)

    fun body(context: Context, warning: AgentLimitWarning): String {
        val resetsAt = warning.resetsAt ?: return context.getString(R.string.agents_limit_resets_unknown)
        val date = Date((resetsAt.toLong() + APPLE_EPOCH_OFFSET_SECONDS) * 1000)
        return context.getString(R.string.agents_limit_resets_at, DateFormat.getTimeFormat(context).format(date))
    }

    fun post(context: Context, warning: AgentLimitWarning) {
        val manager = NotificationManagerCompat.from(context)
        if (!manager.areNotificationsEnabled()) return
        val notification = NotificationCompat.Builder(context, NoticeChannels.idOf(NoticeChannel.Agents))
            .setSmallIcon(R.drawable.ic_widget_computer)
            .setContentTitle(title(context, warning))
            .setContentText(body(context, warning))
            .setContentIntent(OpenIntents.session(context, null))
            .setAutoCancel(true)
            .build()
        try {
            manager.notify("agent-limit-${warning.key}", NoticePoster.NOTICE_ID, notification)
        } catch (denied: SecurityException) {
            DebugLog.w("PeeringNotices", { "the notification permission was withdrawn before posting" }, denied)
        }
    }
}
