package pl.dmq.peering.widget

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.provideContent
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.fillMaxSize
import androidx.glance.text.Text
import pl.dmq.peering.R

/** Which of your Macs this phone has open right now, so a glance says whether a session is up. */
class MacStatusWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val store = WidgetStore(context)
        provideContent { MacStatusContent(store.observe { MacStatusText.of(quickConnect()) }) }
    }
}

@Composable
private fun MacStatusContent(status: MacStatusText) {
    val context = LocalContext.current
    WidgetSurface(modifier = GlanceModifier.clickable(openLink(context, WidgetLink.connect(null)))) {
        Column(modifier = GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.Bottom) {
            val headline = if (status.isConnected) R.string.widget_mac_connected else R.string.widget_status_not_connected
            Text(context.getString(headline), style = display(22), maxLines = 2)
            Text(detail(context, status), style = text(muted, 12), maxLines = 2)
        }
    }
}

private fun detail(context: Context, status: MacStatusText): String {
    val name = status.name ?: return context.getString(R.string.widget_status_none_paired)
    return if (status.others > 0) context.getString(R.string.widget_status_more, name, status.others) else name
}
