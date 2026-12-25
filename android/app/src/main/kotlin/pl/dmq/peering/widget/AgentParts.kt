package pl.dmq.peering.widget

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.action.clickable
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.unit.ColorProvider
import pl.dmq.peering.R

@Composable
internal fun StateTile(chat: AgentChatEntry, size: Int) {
    val drawn = (size * (1 + AgentBitmaps.OVERHANG)).toInt()
    Image(
        ImageProvider(AgentBitmaps.stateTile(LocalContext.current, chat.agentId, chat.tone, size)),
        contentDescription = null,
        modifier = GlanceModifier.size(drawn.dp),
    )
}

@Composable
internal fun PlanBar(chat: AgentChatEntry, widthDp: Int) {
    val context = LocalContext.current
    val bitmap = AgentBitmaps.plan(context, chat.planDone, chat.planTotal, context.getColor(tintRes(chat.tone)), widthDp)
    val height = bitmap.height / MacBitmaps.density(context)
    Image(ImageProvider(bitmap), contentDescription = null, modifier = GlanceModifier.width(widthDp.dp).height(height.dp))
}

private fun tintRes(tone: AgentChatTone): Int = when (tone) {
    AgentChatTone.NEEDS_YOU -> R.color.widget_state_on_dark
    AgentChatTone.FAILED -> R.color.widget_failed
    AgentChatTone.WORKING -> R.color.widget_ink
    AgentChatTone.FINISHED -> R.color.widget_ink_faint
}

/** What the chat is doing, in one line. */
internal fun chatLine(context: Context, chat: AgentChatEntry, stale: Boolean): String =
    WidgetRows.activityLine(chat, stale) ?: when {
        stale -> context.getString(R.string.widget_agent_stale)
        chat.tone == AgentChatTone.NEEDS_YOU -> context.getString(R.string.widget_agent_waiting)
        chat.tone == AgentChatTone.WORKING -> context.getString(R.string.widget_agent_working)
        chat.tone == AgentChatTone.FAILED -> context.getString(R.string.widget_agent_failed)
        else -> context.getString(R.string.widget_agent_finished)
    }

internal fun planText(context: Context, chat: AgentChatEntry): String {
    val number = chat.planStepNumber ?: return context.getString(R.string.widget_plan_done, chat.planDone, chat.planTotal)
    val step = chat.planStep?.let { " · $it" }.orEmpty()
    return context.getString(R.string.widget_plan_step, number, chat.planTotal) + step
}

internal fun lineColor(chat: AgentChatEntry, stale: Boolean): ColorProvider = when {
    stale -> muted
    chat.tone == AgentChatTone.NEEDS_YOU -> onDark
    chat.tone == AgentChatTone.FAILED -> failed
    else -> muted
}

/** The blue button that opens a chat. */
@Composable
internal fun ChatButton(title: String, link: String) {
    val context = LocalContext.current
    Row(
        modifier = GlanceModifier.background(ImageProvider(R.drawable.widget_action)).height(32.dp).padding(horizontal = 14.dp)
            .clickable(openLink(context, link)),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = text(ink, 14, FontWeight.Medium), maxLines = 1)
        Gap(5)
        Icon(R.drawable.ic_widget_answer, ink, 12)
    }
}

/** One agent chat: a tile that says its state, its name, what it is doing and how far along, and Answer when it waits. */
@Composable
internal fun ChatRow(chat: AgentChatEntry, stale: Boolean) {
    val context = LocalContext.current
    val link = WidgetLink.chat(chat.id, chat.hostId)
    Row(
        modifier = GlanceModifier.fillMaxWidth().padding(top = 8.dp).clickable(openLink(context, link)),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        StateTile(chat, 40)
        Gap(9)
        Column(modifier = GlanceModifier.defaultWeight()) {
            Text(chat.title, style = text(ink, 14, FontWeight.Medium), maxLines = 1)
            Text(chatLine(context, chat, stale), style = text(lineColor(chat, stale), 11), maxLines = 1)
            if (chat.hasUnfinishedPlan && !stale) {
                Spacer(GlanceModifier.height(3.dp))
                PlanBar(chat, 130)
            }
        }
        Gap(8)
        if (chat.tone == AgentChatTone.NEEDS_YOU) {
            ChatButton(context.getString(R.string.widget_answer), link)
        } else {
            Icon(R.drawable.ic_widget_chevron, faint, 12)
        }
    }
}

/** A medium widget with one chat to show: whose it is, its name large, what it is doing, and the way in. */
@Composable
internal fun AgentHero(chat: AgentChatEntry, stale: Boolean) {
    val context = LocalContext.current
    Column(modifier = GlanceModifier.fillMaxWidth()) {
        Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            StateTile(chat, 32)
            Gap(8)
            Column(modifier = GlanceModifier.defaultWeight()) {
                val name = WidgetAgent.of(chat.agentId).title ?: context.getString(R.string.widget_agent_fallback_name)
                Text(name, style = text(ink, 13, FontWeight.Medium), maxLines = 1)
                Text(chat.folder, style = text(muted, 11), maxLines = 1)
            }
            val title = if (chat.tone == AgentChatTone.NEEDS_YOU) R.string.widget_answer else R.string.widget_action_open
            ChatButton(context.getString(title), WidgetLink.chat(chat.id, chat.hostId))
        }
        Spacer(GlanceModifier.defaultWeight())
        Text(chat.title, style = display(19), maxLines = 2)
        val color = if (chat.tone == AgentChatTone.WORKING) ink else lineColor(chat, stale = false)
        Text(chatLine(context, chat, stale), style = text(color, 13), maxLines = 1)
        if (chat.hasUnfinishedPlan && !stale) PlanBar(chat, 140)
    }
}
