package pl.dmq.peering.widget

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.provideContent
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.relativeTime

/** Only the chats asking for an answer, each with where it runs, how long it has waited and what it asks to run; a tap opens that chat. */
class WaitingWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(SMALL, MEDIUM, LARGE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val store = WidgetStore(context)
        provideContent {
            val (waiting, computers, nowMillis) = store.observe {
                Triple(agents().needingYou, quickConnect().computers, System.currentTimeMillis())
            }
            WaitingContent(waiting, computers, nowMillis)
        }
    }

    private companion object {
        val SMALL = DpSize(110.dp, 110.dp)
        val MEDIUM = DpSize(250.dp, 110.dp)
        val LARGE = DpSize(250.dp, 250.dp)
    }
}

@Composable
private fun WaitingContent(waiting: List<AgentChatEntry>, computers: List<KnownComputer>, nowMillis: Long) {
    val context = LocalContext.current
    val size = LocalSize.current
    val top = waiting.firstOrNull()
    val link = top?.let { WidgetLink.chat(it.id, it.hostId) } ?: WidgetLink.connect(null)
    WidgetSurface(modifier = GlanceModifier.clickable(openLink(context, link))) {
        Column(modifier = GlanceModifier.fillMaxSize()) {
            Header(context, waiting.size)
            when {
                size.width < 200.dp -> if (top != null) SmallTop(top)
                top == null -> Text(context.getString(R.string.widget_waiting_empty), style = text(muted, 12), modifier = GlanceModifier.padding(top = 10.dp))
                else -> {
                    val height = size.height.value.toInt()
                    val shown = WidgetRows.count(height)
                    waiting.take(shown).forEach { chat ->
                        WaitingRow(chat, WidgetRows.computerName(chat, computers), nowMillis, WidgetRows.showsActivity(height))
                    }
                    WidgetRows.extra(waiting.size, shown)?.let { Text(it, style = text(muted, 12)) }
                }
            }
        }
    }
}

@Composable
private fun Header(context: Context, count: Int) {
    Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Dot(R.drawable.widget_dot_on_dark)
        Gap(6)
        val summary = if (count > 0) context.getString(R.string.widget_waiting_summary, count) else context.getString(R.string.widget_waiting_none)
        Text(summary, style = text(muted, 12, FontWeight.Medium), maxLines = 1)
    }
}

@Composable
private fun SmallTop(chat: AgentChatEntry) {
    val context = LocalContext.current
    Column(modifier = GlanceModifier.fillMaxSize().padding(top = 6.dp)) {
        Text(chat.title, style = text(ink, 17, FontWeight.Bold), maxLines = 2)
        chat.activity?.let { Text(it, style = text(muted, 12), maxLines = 2) }
        Spacer(GlanceModifier.defaultWeight())
        ChatButton(context.getString(R.string.widget_answer), WidgetLink.chat(chat.id, chat.hostId))
    }
}

@Composable
private fun WaitingRow(chat: AgentChatEntry, computerName: String?, nowMillis: Long, showsActivity: Boolean) {
    val context = LocalContext.current
    val link = WidgetLink.chat(chat.id, chat.hostId)
    val waited = context.resources.relativeTime(chat.updatedAtSeconds * MILLIS_PER_SECOND, nowMillis)
    val place = WidgetRows.location(computerName, chat.folder)
    Row(
        modifier = GlanceModifier.fillMaxWidth().padding(top = 8.dp).clickable(openLink(context, link)),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Image(
            ImageProvider(AgentBitmaps.quietTile(context, chat.agentId, TILE)),
            contentDescription = null,
            modifier = GlanceModifier.size(TILE.dp),
        )
        Gap(10)
        Column(modifier = GlanceModifier.defaultWeight()) {
            Text(chat.title, style = text(ink, 14, FontWeight.Medium), maxLines = 1)
            Text(if (place.isEmpty()) waited else "$place · $waited", style = text(muted, 11), maxLines = 1)
            if (showsActivity) chat.activity?.let { Text(it, style = text(muted, 11), maxLines = 1) }
        }
        Gap(8)
        ChatButton(context.getString(R.string.widget_answer), link)
    }
}

private const val MILLIS_PER_SECOND = 1_000L
private const val TILE = 36
