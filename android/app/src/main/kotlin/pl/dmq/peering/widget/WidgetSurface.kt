package pl.dmq.peering.widget

import android.content.Context
import android.graphics.Bitmap
import android.text.format.DateUtils
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.action.clickable
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.text.FontFamily
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import pl.dmq.peering.R

/** The serif a widget leads with, as the app's display face is. */
internal fun display(size: Int) = TextStyle(color = ink, fontSize = size.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Serif)

/** Every widget's surface: the flat near-black, or [backdrop] over it, with the content inset from the edges. */
@Composable
internal fun WidgetSurface(backdrop: Bitmap? = null, modifier: GlanceModifier = GlanceModifier, content: @Composable () -> Unit) {
    Box(
        modifier = GlanceModifier.fillMaxSize().appWidgetBackground()
            .background(ImageProvider(R.drawable.widget_container))
            .cornerRadius(R.dimen.widget_corner_container)
            .then(modifier),
    ) {
        if (backdrop != null) {
            Image(ImageProvider(backdrop), contentDescription = null, contentScale = ContentScale.Crop, modifier = GlanceModifier.fillMaxSize())
        }
        Box(modifier = GlanceModifier.fillMaxSize().padding(14.dp)) { content() }
    }
}

/** A widget's primary action, blue as the app's primary buttons are. Round with only its symbol where words do not fit. */
@Composable
internal fun ActionButton(action: MacWidgetAction, macName: String, hostId: String, compact: Boolean) {
    val context = LocalContext.current
    val title = context.getString(action.title)
    val tap = GlanceModifier.background(ImageProvider(R.drawable.widget_action)).clickable(openLink(context, action.link(hostId)))
    if (compact) {
        Box(modifier = tap.size(30.dp).semantics { contentDescription = "$title, $macName" }, contentAlignment = Alignment.Center) {
            Symbol(action.symbol, 14)
        }
    } else {
        Row(modifier = tap.height(32.dp).padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = text(ink, 14, FontWeight.Medium), maxLines = 1)
            Gap(5)
            Symbol(action.symbol, 12)
        }
    }
}

@Composable
private fun Symbol(drawable: Int, size: Int) {
    Image(ImageProvider(drawable), contentDescription = null, colorFilter = ColorFilter.tint(ink), modifier = GlanceModifier.size(size.dp))
}

internal fun MacWidgetStatus.labelRes(): Int = when (this) {
    MacWidgetStatus.InUse -> R.string.widget_mac_in_use
    MacWidgetStatus.Connected -> R.string.widget_mac_connected
    is MacWidgetStatus.Locked -> R.string.widget_mac_locked
    is MacWidgetStatus.Offline -> R.string.widget_mac_offline
    is MacWidgetStatus.LastConnected -> R.string.widget_mac_last_connected
    MacWidgetStatus.NeverConnected -> R.string.widget_mac_never
}

/** "Last connected · 5 minutes ago" in one line, the time dropped when there is none. */
internal fun statusLine(context: Context, status: MacWidgetStatus, nowMillis: Long): String {
    val label = context.getString(status.labelRes())
    val date = status.dateMillis ?: return label
    return "$label · " + DateUtils.getRelativeTimeSpanString(date, nowMillis, DateUtils.MINUTE_IN_MILLIS)
}

internal val MacWidgetStatus.isAsleep: Boolean get() = this is MacWidgetStatus.Offline
