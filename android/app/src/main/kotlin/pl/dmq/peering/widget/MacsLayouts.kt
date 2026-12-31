package pl.dmq.peering.widget

import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.width
import androidx.glance.text.Text
import pl.dmq.peering.R
import pl.dmq.peering.session.hosts.ComputerFrame

/** A computer drawn at [width] dp of a MacBook's lid, shrunk when the space is narrower. */
@Composable
internal fun Figure(row: MacRow?, width: Int, modifier: GlanceModifier = GlanceModifier) {
    val context = LocalContext.current
    val bitmap = MacBitmaps.figure(context, row?.wallpaper, width.toFloat(), row?.status?.isAsleep == true, row?.mac?.frame ?: ComputerFrame.MacBook)
    val density = MacBitmaps.density(context)
    Image(
        provider = ImageProvider(bitmap),
        contentDescription = null,
        contentScale = ContentScale.Fit,
        modifier = modifier.width((bitmap.width / density).dp).height((bitmap.height / density).dp),
    )
}

@Composable
internal fun NoMac(figureWidth: Int) {
    val context = LocalContext.current
    Column(modifier = GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
        Figure(null, figureWidth)
        Spacer(GlanceModifier.height(10.dp))
        Text(context.getString(R.string.widget_macs_empty_title), style = display(19), maxLines = 1)
        Text(context.getString(R.string.widget_macs_empty_detail), style = text(muted, 12), maxLines = 2)
    }
}

@Composable
internal fun SmallMac(row: MacRow, nowMillis: Long) {
    Column(modifier = GlanceModifier.fillMaxSize()) {
        Box(modifier = GlanceModifier.fillMaxWidth(), contentAlignment = Alignment.TopEnd) {
            ActionButton(MacWidgetAction.of(row.status), row.mac.name, row.mac.id, compact = true)
        }
        Spacer(GlanceModifier.defaultWeight())
        Text(row.mac.name, style = display(21), maxLines = 2)
        StatusText(row, nowMillis)
    }
}

@Composable
internal fun MediumMac(row: MacRow, nowMillis: Long) {
    Row(modifier = GlanceModifier.fillMaxSize()) {
        Column(modifier = GlanceModifier.width(122.dp).fillMaxHeight()) {
            Text(row.mac.name, style = display(20), maxLines = 1)
            StatusText(row, nowMillis)
            AgentStat(row)
            Spacer(GlanceModifier.defaultWeight())
            ActionButton(MacWidgetAction.of(row.status), row.mac.name, row.mac.id, compact = false)
        }
        Gap(10)
        Box(modifier = GlanceModifier.defaultWeight().fillMaxHeight(), contentAlignment = Alignment.BottomEnd) {
            val room = ((LocalSize.current.width.value - MEDIUM_TAKEN) / BASE_OVERHANG).toInt()
            Figure(row, room.coerceIn(56, 150))
        }
    }
}

/** The first Mac large; with more, a smaller picture beside it and up to four rows under a rule. */
@Composable
internal fun LargeMacs(model: MacsModel) {
    val first = model.macs.first()
    val others = model.macs.drop(1)
    val width = LocalSize.current.width.value - 28
    Column(modifier = GlanceModifier.fillMaxSize()) {
        if (others.isEmpty()) {
            Box(modifier = GlanceModifier.fillMaxWidth().defaultWeight(), contentAlignment = Alignment.Center) {
                Figure(first, (width / BASE_OVERHANG).toInt().coerceAtMost(250))
            }
            Hero(first, model.nowMillis, nameSize = 26)
        } else {
            Row(modifier = GlanceModifier.fillMaxWidth().height(HERO_HEIGHT.dp), verticalAlignment = Alignment.CenterVertically) {
                Figure(first, (width / 2 / BASE_OVERHANG).toInt().coerceAtMost(158))
                Gap(20)
                Hero(first, model.nowMillis, nameSize = 24)
            }
            Spacer(GlanceModifier.height(10.dp))
            Spacer(GlanceModifier.fillMaxWidth().height(1.dp).background(ImageProvider(R.drawable.widget_hairline)))
            val fits = ((LocalSize.current.height.value - HERO_HEIGHT - LIST_TAKEN) / ROW_HEIGHT).toInt().coerceIn(1, 4)
            Column(modifier = GlanceModifier.fillMaxWidth().defaultWeight()) {
                others.take(fits).forEach { MacListRow(it, model.nowMillis) }
            }
        }
    }
}

@Composable
private fun Hero(row: MacRow, nowMillis: Long, nameSize: Int) {
    Column {
        Text(row.mac.name, style = display(nameSize), maxLines = 1)
        StatusText(row, nowMillis)
        Spacer(GlanceModifier.height(8.dp))
        ActionButton(MacWidgetAction.of(row.status), row.mac.name, row.mac.id, compact = false)
    }
}

@Composable
private fun MacListRow(row: MacRow, nowMillis: Long) {
    Row(modifier = GlanceModifier.fillMaxWidth().height(ROW_HEIGHT.dp), verticalAlignment = Alignment.CenterVertically) {
        Figure(row, 56)
        Gap(12)
        Column(modifier = GlanceModifier.defaultWeight()) {
            Text(row.mac.name, style = text(ink, 14), maxLines = 1)
            StatusText(row, nowMillis)
        }
        Gap(8)
        ActionButton(MacWidgetAction.of(row.status), row.mac.name, row.mac.id, compact = true)
    }
}

@Composable
private fun StatusText(row: MacRow, nowMillis: Long) {
    Text(statusLine(LocalContext.current, row.status, nowMillis), style = text(muted, 12), maxLines = 1)
}

/** What this Mac's agent chats are doing, only when there is something to say: waiting on the person first, else busy. */
@Composable
private fun AgentStat(row: MacRow) {
    val context = LocalContext.current
    when {
        row.waitingChats > 0 -> Text(context.getString(R.string.widget_waiting_summary, row.waitingChats), style = text(onDark, 12), maxLines = 1)
        row.workingChats > 0 -> Text(context.getString(R.string.widget_agents_working, row.workingChats), style = text(muted, 12), maxLines = 1)
    }
}

/** A Mac's base is wider than its lid by this much. */
private const val BASE_OVERHANG = 1.14f

/** The medium widget's insets, text column and gap. */
private const val MEDIUM_TAKEN = 160
private const val HERO_HEIGHT = 110

/** The large widget's insets, rule and gap. */
private const val LIST_TAKEN = 40
private const val ROW_HEIGHT = 44
