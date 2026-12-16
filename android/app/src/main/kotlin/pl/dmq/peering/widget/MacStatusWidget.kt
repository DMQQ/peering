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
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.unit.ColorProvider
import pl.dmq.peering.R

/** Whether the phone has a session open to a computer: its name, how it stands, what its chats are doing, and the action a tap takes. */
class MacStatusWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(SMALL, WIDE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val store = WidgetStore(context)
        val model = MacStatusModel.of(store.quickConnect(), store.agents())
        val headlineId = store.quickConnect().headline?.id
        provideContent { MacStatusContent(model, headlineId) }
    }

    private companion object {
        val SMALL = DpSize(110.dp, 110.dp)
        val WIDE = DpSize(250.dp, 110.dp)
    }
}

@Composable
private fun MacStatusContent(model: MacStatusModel, headlineId: String?) {
    val context = LocalContext.current
    val root = GlanceModifier.fillMaxSize().appWidgetBackground().background(ImageProvider(R.drawable.widget_container)).padding(12.dp)
    val tint = if (model.presence == ComputerPresence.CONNECTED) stateBlue else muted
    Row(modifier = root.clickable(openLink(context, WidgetLink.connect(headlineId))), verticalAlignment = Alignment.Bottom) {
        Column(modifier = GlanceModifier.defaultWeight()) {
            Details(context, model)
            Spacer(GlanceModifier.defaultWeight())
            if (model.name != null) {
                ActionLabel(context.getString(if (model.opensSession) R.string.widget_action_open else R.string.widget_action_connect))
            }
        }
        if (LocalSize.current.width >= 200.dp) {
            Gap(8)
            Icon(R.drawable.ic_widget_computer, tint, 72)
        }
    }
}

@Composable
private fun Details(context: Context, model: MacStatusModel) {
    if (LocalSize.current.width < 200.dp) Icon(R.drawable.ic_widget_computer, if (model.presence == ComputerPresence.CONNECTED) stateBlue else muted, 22)
    Spacer(GlanceModifier.height(6.dp))
    Text(
        model.name ?: context.getString(R.string.widget_status_none_paired),
        style = text(ink, 18, FontWeight.Bold),
        maxLines = 2,
    )
    model.presence?.let { presence -> Text(context.getString(presence.labelRes()), style = text(presence.color(), 12, FontWeight.Medium), maxLines = 1) }
    when {
        model.waitingChats > 0 -> Text(context.getString(R.string.widget_waiting_summary, model.waitingChats), style = text(stateBlue, 11), maxLines = 1)
        model.workingChats > 0 -> Text(context.getString(R.string.widget_agents_working, model.workingChats), style = text(muted, 11), maxLines = 1)
    }
}

private fun ComputerPresence.labelRes(): Int = when (this) {
    ComputerPresence.CONNECTED -> R.string.widget_status_connected
    ComputerPresence.ONLINE -> R.string.widget_mac_online
    ComputerPresence.OFFLINE -> R.string.widget_mac_offline
}

private fun ComputerPresence.color(): ColorProvider = if (this == ComputerPresence.CONNECTED) stateBlue else muted
