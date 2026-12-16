package pl.dmq.peering.widget

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ColumnScope
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.unit.ColorProvider
import pl.dmq.peering.R

/** The running and recent agent chats with their state, the step they are on, and an Answer button on one waiting; a tap opens the chat. */
class AgentsWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(SMALL, WIDE, TALL, LARGE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val snapshot = WidgetStore(context).agents()
        val nowSeconds = System.currentTimeMillis() / MILLIS_PER_SECOND
        provideContent { AgentsContent(snapshot, snapshot.isStale(nowSeconds)) }
    }

    private companion object {
        val SMALL = DpSize(110.dp, 110.dp)
        val WIDE = DpSize(250.dp, 110.dp)
        val TALL = DpSize(250.dp, 220.dp)
        val LARGE = DpSize(250.dp, 280.dp)
        const val MILLIS_PER_SECOND = 1_000L
    }
}

@Composable
private fun AgentsContent(snapshot: AgentsSnapshot, stale: Boolean) {
    val context = LocalContext.current
    val size = LocalSize.current
    val top = snapshot.chats.firstOrNull()
    val root = GlanceModifier.fillMaxSize().appWidgetBackground().background(ImageProvider(R.drawable.widget_container)).padding(12.dp)
    if (size.width < 200.dp) {
        val link = top?.let { WidgetLink.chat(it.id, it.hostId) } ?: WidgetLink.connect(null)
        Column(modifier = root.clickable(openLink(context, link))) {
            if (top == null) EmptyText(context) else SmallChat(context, top, snapshot.chats.size - 1, stale)
        }
    } else {
        val shown = WidgetRows.count(size.height.value.toInt())
        Column(modifier = root) {
            if (top == null) {
                EmptyText(context)
            } else {
                Header(context, snapshot)
                Spacer(GlanceModifier.height(8.dp))
                snapshot.chats.take(shown).forEach { chat ->
                    ChatRow(context, chat, stale)
                    Spacer(GlanceModifier.height(6.dp))
                }
                WidgetRows.extra(snapshot.chats.size, shown)?.let { Text(it, style = text(faint, 11, FontWeight.Medium)) }
            }
        }
    }
}

/** The label with the count of chats waiting and the count working, each as a small pill. */
@Composable
private fun Header(context: Context, snapshot: AgentsSnapshot) {
    Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(context.getString(R.string.widget_agents_label), style = text(muted, 11, FontWeight.Medium))
        Spacer(GlanceModifier.defaultWeight())
        if (snapshot.waiting > 0) {
            Pill(context.getString(R.string.widget_agents_waiting, snapshot.waiting), stateBlue, R.drawable.widget_tile_waiting)
        }
        if (snapshot.working > 0) {
            Gap(6)
            Pill(context.getString(R.string.widget_agents_working, snapshot.working), ink, R.drawable.widget_tile)
        }
    }
}

@Composable
private fun Pill(label: String, color: ColorProvider, background: Int) {
    Box(modifier = GlanceModifier.background(ImageProvider(background)).padding(horizontal = 8.dp, vertical = 2.dp)) {
        Text(label, style = text(color, 11, FontWeight.Medium), maxLines = 1)
    }
}

@Composable
private fun EmptyText(context: Context) {
    Column {
        Text(context.getString(R.string.widget_agents_empty_title), style = text(ink, 15, FontWeight.Bold))
        Text(context.getString(R.string.widget_agents_empty_detail), style = text(muted, 11))
    }
}

@Composable
private fun ColumnScope.SmallChat(context: Context, chat: AgentChatEntry, others: Int, stale: Boolean) {
    Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
        StateTile(chat.tone, 38)
        Spacer(GlanceModifier.defaultWeight())
        WidgetRows.extra(others + 1, 1)?.let { Pill(it, muted, R.drawable.widget_tile) }
    }
    Spacer(GlanceModifier.defaultWeight())
    Text(chat.title, style = text(ink, 17, FontWeight.Bold), maxLines = 1)
    Text(statusLine(context, chat, stale), style = text(statusColor(chat, stale), 12, FontWeight.Medium), maxLines = 2)
    if (chat.hasUnfinishedPlan && !stale) {
        Spacer(GlanceModifier.height(6.dp))
        PlanSegments(chat.planDone, chat.planTotal)
    }
}

@Composable
private fun ChatRow(context: Context, chat: AgentChatEntry, stale: Boolean) {
    Row(
        modifier = GlanceModifier
            .fillMaxWidth()
            .background(ImageProvider(R.drawable.widget_row))
            .padding(horizontal = 10.dp, vertical = 8.dp)
            .clickable(openLink(context, WidgetLink.chat(chat.id, chat.hostId))),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        StateTile(chat.tone, 40)
        Gap(11)
        Column(modifier = GlanceModifier.defaultWeight()) {
            Text(chat.title, style = text(ink, 13, FontWeight.Medium), maxLines = 1)
            Text(statusLine(context, chat, stale), style = text(statusColor(chat, stale), 11, FontWeight.Medium), maxLines = 1)
            if (chat.hasUnfinishedPlan && !stale) {
                Spacer(GlanceModifier.height(4.dp))
                PlanSegments(chat.planDone, chat.planTotal, GlanceModifier.width(PLAN_WIDTH.dp))
            }
        }
        Gap(8)
        if (chat.tone == AgentChatTone.NEEDS_YOU && !stale) {
            ActionLabel(context.getString(R.string.widget_answer))
        } else {
            Icon(R.drawable.ic_widget_chevron, faint, 14)
        }
    }
}

private fun statusLine(context: Context, chat: AgentChatEntry, stale: Boolean): String =
    WidgetRows.activityLine(chat, stale) ?: when {
        stale -> context.getString(R.string.widget_agent_stale)
        chat.tone == AgentChatTone.NEEDS_YOU -> context.getString(R.string.widget_agent_waiting)
        chat.tone == AgentChatTone.WORKING -> context.getString(R.string.widget_agent_working)
        chat.tone == AgentChatTone.FAILED -> context.getString(R.string.widget_agent_failed)
        else -> context.getString(R.string.widget_agent_finished)
    }

private fun statusColor(chat: AgentChatEntry, stale: Boolean): ColorProvider = when {
    stale -> muted
    chat.tone == AgentChatTone.NEEDS_YOU -> stateBlue
    chat.tone == AgentChatTone.FAILED -> failed
    else -> muted
}

private const val PLAN_WIDTH = 130
