package pl.dmq.peering.background

import android.app.Notification
import android.content.Context
import androidx.core.app.NotificationCompat
import pl.dmq.peering.R
import pl.dmq.peering.session.agent.AgentStanding
import pl.dmq.peering.session.notices.AgentCard
import pl.dmq.peering.widget.MacBitmaps

/** The agent chat that matters most: its title, how it stands, what it asks or the step it is on, and Review or Open. */
internal object AgentCardNotification {
    /** A backstop for a notification whose process died: a turn quiet this long is gone, and each update restarts it. */
    private const val STALE_AFTER_MILLIS = 2L * 60 * 60 * 1000
    private const val WALLPAPER_PIXELS = 240

    fun build(context: Context, card: AgentCard): Notification {
        val status = status(context, card)
        val lines = listOfNotNull(status, card.ask, planLine(context, card))
        val open = OpenIntents.chat(context, card.chatId, card.hostId)
        val waiting = card.standing == AgentStanding.NeedsYou
        val busy = waiting || card.standing == AgentStanding.Working
        val builder = NotificationCompat.Builder(context, NoticeChannels.SESSION)
            .setSmallIcon(R.drawable.ic_widget_agents)
            .setContentTitle(card.title)
            .setContentText(card.ask ?: status)
            .setStyle(NotificationCompat.BigTextStyle().bigText(lines.joinToString("\n")))
            .setLargeIcon(MacBitmaps.wallpaper(context, card.hostId, WALLPAPER_PIXELS))
            .setContentIntent(open)
            .addAction(0, context.getString(if (waiting) R.string.agent_card_review else R.string.widget_action_open), open)
            .setOngoing(busy)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setShowWhen(false)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setPriority(NotificationCompat.PRIORITY_LOW)
        card.plan?.let { builder.setProgress(it.total, it.done, false) }
        if (busy) builder.setTimeoutAfter(STALE_AFTER_MILLIS)
        return builder.build()
    }

    private fun status(context: Context, card: AgentCard): String {
        val base = when (card.standing) {
            AgentStanding.NeedsYou -> context.getString(R.string.widget_agent_waiting)
            AgentStanding.Working -> card.activity ?: context.getString(R.string.widget_agent_working)
            AgentStanding.Finished -> context.getString(R.string.widget_agent_finished)
            AgentStanding.Failed -> context.getString(R.string.widget_agent_failed)
        }
        return if (card.others > 0) context.getString(R.string.agent_card_more, base, card.others) else base
    }

    private fun planLine(context: Context, card: AgentCard): String? {
        val plan = card.plan ?: return null
        val number = plan.stepNumber?.let { context.getString(R.string.widget_plan_step, it, plan.total) }
        return listOfNotNull(number, plan.step).joinToString(" · ").ifEmpty { null }
    }
}
