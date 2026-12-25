package pl.dmq.peering.widget

import android.content.Context
import android.text.format.DateUtils
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import pl.dmq.peering.R

/** Scheduled agent runs: which is running now, how the last one ended, and when the next starts. */
class RoutinesWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val store = WidgetStore(context)
        provideContent {
            val (snapshot, nowMillis) = store.observe { routines() to System.currentTimeMillis() }
            RoutinesContent(snapshot, nowMillis)
        }
    }
}

@Composable
private fun RoutinesContent(snapshot: RoutinesSnapshot, nowMillis: Long) {
    val context = LocalContext.current
    val lead = RoutineLead.of(snapshot.routines)
    WidgetSurface(modifier = GlanceModifier.clickable(openLink(context, WidgetLink.connect(null)))) {
        Row(modifier = GlanceModifier.fillMaxSize()) {
            Column(modifier = GlanceModifier.width(118.dp).fillMaxHeight(), verticalAlignment = Alignment.Bottom) {
                Text(lead?.name ?: context.getString(R.string.widget_routines_none), style = display(20), maxLines = 2)
                val detail = lead?.let { status(context, it, nowMillis) } ?: context.getString(R.string.widget_routines_empty)
                Text(detail, style = text(muted, 12), maxLines = if (lead == null) 4 else 2)
            }
            Gap(16)
            Spacer(GlanceModifier.width(1.dp).fillMaxHeight().background(ImageProvider(R.drawable.widget_hairline)))
            Gap(16)
            Column(modifier = GlanceModifier.defaultWeight()) {
                snapshot.routines.filter { it.id != lead?.id }.take(2).forEach { RoutineRow(it, nowMillis) }
            }
        }
    }
}

@Composable
private fun RoutineRow(routine: RoutineEntry, nowMillis: Long) {
    Row(modifier = GlanceModifier.padding(bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Dot(
            when (routine.tone) {
                RoutineTone.RUNNING -> R.drawable.widget_dot_on_dark
                RoutineTone.FAILED -> R.drawable.widget_dot_failed
                else -> R.drawable.widget_dot_faint
            },
        )
        Gap(10)
        Column {
            Text(routine.name, style = text(ink, 14, FontWeight.Medium), maxLines = 1)
            Text(status(LocalContext.current, routine, nowMillis), style = text(muted, 11), maxLines = 1)
        }
    }
}

private fun status(context: Context, routine: RoutineEntry, nowMillis: Long): String {
    if (!routine.isEnabled) return context.getString(R.string.widget_routine_off)
    return when (routine.tone) {
        RoutineTone.RUNNING -> context.getString(R.string.widget_routine_running)
        RoutineTone.FAILED -> context.getString(R.string.widget_routine_failed)
        RoutineTone.STOPPED -> context.getString(R.string.widget_routine_stopped)
        RoutineTone.SKIPPED -> context.getString(R.string.widget_routine_skipped)
        RoutineTone.SUCCEEDED, RoutineTone.NEVER_RUN -> {
            val next = routine.nextRunAtMillis
            when {
                next != null -> context.getString(
                    R.string.widget_routine_next,
                    DateUtils.getRelativeTimeSpanString(next, nowMillis, DateUtils.MINUTE_IN_MILLIS),
                )
                routine.tone == RoutineTone.SUCCEEDED -> context.getString(R.string.widget_routine_done)
                else -> context.getString(R.string.widget_routine_not_run)
            }
        }
    }
}
