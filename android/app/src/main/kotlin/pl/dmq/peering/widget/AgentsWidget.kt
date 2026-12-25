package pl.dmq.peering.widget

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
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
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import pl.dmq.peering.R

/** The running and recent agent chats with their state, the step they are on, and Answer on one waiting; a tap opens the chat. */
class AgentsWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(SMALL, MEDIUM, LARGE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val store = WidgetStore(context)
        provideContent {
            val (snapshot, stale, wallpaper) = store.observe {
                val snapshot = agents()
                Triple(
                    snapshot,
                    snapshot.isStale(System.currentTimeMillis() / MILLIS_PER_SECOND),
                    MacBitmaps.wallpaper(context, snapshot.chats.firstOrNull()?.hostId, WALLPAPER_PIXELS),
                )
            }
            AgentsContent(snapshot, stale, wallpaper)
        }
    }

    private companion object {
        val SMALL = DpSize(110.dp, 110.dp)
        val MEDIUM = DpSize(250.dp, 110.dp)
        val LARGE = DpSize(250.dp, 250.dp)
        const val MILLIS_PER_SECOND = 1_000L
        const val WALLPAPER_PIXELS = 400
    }
}

@Composable
private fun AgentsContent(snapshot: AgentsSnapshot, stale: Boolean, wallpaper: Bitmap?) {
    val context = LocalContext.current
    val size = LocalSize.current
    val top = snapshot.chats.firstOrNull()
    val backdrop = MacBitmaps.backdrop(context, wallpaper, ambient = true, asleep = false, size.width.value, size.height.value)
    val link = top?.let { WidgetLink.chat(it.id, it.hostId) } ?: WidgetLink.connect(null)
    WidgetSurface(backdrop, GlanceModifier.clickable(openLink(context, link))) {
        val shown = WidgetRows.count(size.height.value.toInt())
        when {
            top == null -> EmptyChats()
            size.width < 200.dp -> SmallChat(top, snapshot.chats.size - 1, stale)
            size.height < 250.dp && snapshot.chats.size == 1 -> AgentHero(top, stale)
            else -> Column(modifier = GlanceModifier.fillMaxSize()) {
                Header(snapshot)
                snapshot.chats.take(shown).forEach { ChatRow(it, stale) }
            }
        }
    }
}

/** How many chats are waiting and how many are working. */
@Composable
private fun Header(snapshot: AgentsSnapshot) {
    val context = LocalContext.current
    Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(context.getString(R.string.widget_agents_label), style = text(muted, 12, FontWeight.Medium))
        Spacer(GlanceModifier.defaultWeight())
        if (snapshot.waiting > 0) {
            Text(context.getString(R.string.widget_agents_waiting, snapshot.waiting), style = text(onDark, 12, FontWeight.Medium))
        }
        if (snapshot.working > 0) {
            Gap(8)
            Text(context.getString(R.string.widget_agents_working, snapshot.working), style = text(muted, 12, FontWeight.Medium))
        }
    }
}

@Composable
private fun EmptyChats() {
    val context = LocalContext.current
    Column(modifier = GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
        Text(context.getString(R.string.widget_agents_empty_title), style = display(20), maxLines = 2)
        Text(context.getString(R.string.widget_agents_empty_detail), style = text(muted, 12), maxLines = 2)
    }
}

@Composable
private fun SmallChat(chat: AgentChatEntry, others: Int, stale: Boolean) {
    val context = LocalContext.current
    Column(modifier = GlanceModifier.fillMaxSize()) {
        Row(modifier = GlanceModifier.fillMaxWidth()) {
            StateTile(chat, 38)
            Spacer(GlanceModifier.defaultWeight())
            WidgetRows.extra(others + 1, 1)?.let { Text(it, style = text(muted, 12, FontWeight.Medium)) }
        }
        Spacer(GlanceModifier.defaultWeight())
        Text(chat.title, style = display(17), maxLines = 1)
        val planned = chat.hasUnfinishedPlan && !stale
        val detail = if (planned) planText(context, chat) else chatLine(context, chat, stale)
        val color = if (chat.tone == AgentChatTone.WORKING) muted else lineColor(chat, stale = false)
        Text(detail, style = text(color, 12), maxLines = 2)
        if (planned) {
            Spacer(GlanceModifier.height(8.dp))
            PlanBar(chat, (LocalSize.current.width.value - 28).toInt())
        }
    }
}
