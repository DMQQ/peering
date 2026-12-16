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
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.relativeTime

/** Only the chats asking for an answer, each with where it runs, how long it has waited and what it asks to run; a tap opens that chat. */
class WaitingWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(SMALL, WIDE, TALL, LARGE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val store = WidgetStore(context)
        val waiting = store.agents().needingYou
        val computers = store.quickConnect().computers
        val nowMillis = System.currentTimeMillis()
        provideContent { WaitingContent(waiting, computers, nowMillis) }
    }

    private companion object {
        val SMALL = DpSize(110.dp, 110.dp)
        val WIDE = DpSize(250.dp, 110.dp)
        val TALL = DpSize(250.dp, 220.dp)
        val LARGE = DpSize(250.dp, 280.dp)
    }
}

@Composable
private fun WaitingContent(waiting: List<AgentChatEntry>, computers: List<KnownComputer>, nowMillis: Long) {
    val context = LocalContext.current
    val size = LocalSize.current
    val top = waiting.firstOrNull()
    val root = GlanceModifier.fillMaxSize().appWidgetBackground().background(ImageProvider(R.drawable.widget_container)).padding(12.dp)
    if (size.width < 200.dp) {
        val link = top?.let { WidgetLink.chat(it.id, it.hostId) } ?: WidgetLink.connect(null)
        Column(modifier = root.clickable(openLink(context, link))) {
            Header(context, waiting.size)
            Spacer(GlanceModifier.height(6.dp))
            if (top != null) SmallTop(context, top)
            Spacer(GlanceModifier.defaultWeight())
            if (top != null) ActionLabel(context.getString(R.string.widget_answer))
        }
    } else {
        val height = size.height.value.toInt()
        val shown = WidgetRows.count(height)
        Column(modifier = root) {
            Header(context, waiting.size)
            Spacer(GlanceModifier.height(10.dp))
            if (top == null) {
                Text(context.getString(R.string.widget_waiting_empty), style = text(muted, 12))
            } else {
                waiting.take(shown).forEach { chat ->
                    WaitingRow(context, chat, WidgetRows.computerName(chat, computers), nowMillis, WidgetRows.showsActivity(height))
                    Spacer(GlanceModifier.height(6.dp))
                }
                WidgetRows.extra(waiting.size, shown)?.let { Text(it, style = text(faint, 11, FontWeight.Medium)) }
            }
        }
    }
}

@Composable
private fun Header(context: Context, count: Int) {
    Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Dot(if (count > 0) R.drawable.widget_dot_active else R.drawable.widget_dot_faint)
        Gap(6)
        val summary = if (count > 0) context.getString(R.string.widget_waiting_summary, count) else context.getString(R.string.widget_waiting_none)
        Text(summary, style = text(muted, 11, FontWeight.Medium), maxLines = 1)
    }
}

@Composable
private fun SmallTop(context: Context, chat: AgentChatEntry) {
    Text(chat.title, style = text(ink, 17, FontWeight.Bold), maxLines = 2)
    chat.activity?.let { Text(it, style = text(muted, 12), maxLines = 2) }
}

@Composable
private fun WaitingRow(context: Context, chat: AgentChatEntry, computerName: String?, nowMillis: Long, showsActivity: Boolean) {
    val waited = context.resources.relativeTime(chat.updatedAtSeconds * MILLIS_PER_SECOND, nowMillis)
    val place = WidgetRows.location(computerName, chat.folder)
    Row(
        modifier = GlanceModifier
            .fillMaxWidth()
            .background(ImageProvider(R.drawable.widget_row))
            .padding(horizontal = 10.dp, vertical = 8.dp)
            .clickable(openLink(context, WidgetLink.chat(chat.id, chat.hostId))),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        StateTile(chat.tone, 36)
        Gap(10)
        Column(modifier = GlanceModifier.defaultWeight()) {
            Text(chat.title, style = text(ink, 13, FontWeight.Medium), maxLines = 1)
            Text(if (place.isEmpty()) waited else "$place · $waited", style = text(faint, 10, FontWeight.Medium), maxLines = 1)
            if (showsActivity) chat.activity?.let { Text(it, style = codeText(muted, 10), maxLines = 1) }
        }
        Gap(8)
        ActionLabel(context.getString(R.string.widget_answer))
    }
}

private const val MILLIS_PER_SECOND = 1_000L
