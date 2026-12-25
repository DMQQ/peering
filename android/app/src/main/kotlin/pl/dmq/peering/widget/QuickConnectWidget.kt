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

/**
 * Your Macs: the small widget is the Mac's wallpaper, the larger ones draw the Mac showing it. The class keeps its
 * older name so widgets people already placed stay.
 */
class QuickConnectWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(SMALL, MEDIUM, LARGE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val store = WidgetStore(context)
        provideContent {
            MacsContent(store.observe { MacsModel.load(context, quickConnect(), agents(), System.currentTimeMillis()) })
        }
    }

    private companion object {
        val SMALL = DpSize(110.dp, 110.dp)
        val MEDIUM = DpSize(250.dp, 110.dp)
        val LARGE = DpSize(250.dp, 250.dp)
    }
}

@Composable
private fun MacsContent(model: MacsModel) {
    val context = LocalContext.current
    val size = LocalSize.current
    val first = model.macs.firstOrNull()
    if (first == null) {
        WidgetSurface(modifier = GlanceModifier.clickable(openLink(context, WidgetLink.connect(null)))) {
            NoMac(figureWidth = if (size.width < MEDIUM_WIDTH) 64 else 96)
        }
        return
    }
    val small = size.width < MEDIUM_WIDTH
    val backdrop: Bitmap? = MacBitmaps.backdrop(
        context, first.wallpaper, ambient = !small, asleep = first.status.isAsleep, size.width.value, size.height.value,
    )
    val tap = openLink(context, MacWidgetAction.of(first.status).link(first.mac.id))
    WidgetSurface(backdrop, GlanceModifier.clickable(tap)) {
        when {
            small -> SmallMac(first, model.nowMillis)
            size.height < LARGE_HEIGHT -> MediumMac(first, model.nowMillis)
            else -> LargeMacs(model)
        }
    }
}

private val MEDIUM_WIDTH = 200.dp
private val LARGE_HEIGHT = 230.dp
