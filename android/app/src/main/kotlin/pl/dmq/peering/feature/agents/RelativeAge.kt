package pl.dmq.peering.feature.agents

import pl.dmq.peering.R
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.runtime.Composable
/** How long ago something happened, in the coarsest unit that reads naturally. */
sealed interface RelativeAge {
    data object JustNow : RelativeAge

    data class Minutes(val count: Int) : RelativeAge

    data class Hours(val count: Int) : RelativeAge

    data class Days(val count: Int) : RelativeAge

    companion object {
        fun between(nowUnix: Long, thenUnix: Long): RelativeAge {
            val seconds = nowUnix - thenUnix
            return when {
                seconds < SECONDS_PER_MINUTE -> JustNow
                seconds < SECONDS_PER_HOUR -> Minutes((seconds / SECONDS_PER_MINUTE).toInt())
                seconds < SECONDS_PER_DAY -> Hours((seconds / SECONDS_PER_HOUR).toInt())
                else -> Days((seconds / SECONDS_PER_DAY).toInt())
            }
        }

        private const val SECONDS_PER_MINUTE = 60L
        private const val SECONDS_PER_HOUR = 3_600L
        private const val SECONDS_PER_DAY = 86_400L
    }
}

@Composable
internal fun lastActivityLabel(unixSeconds: Long): String {
    val now = System.currentTimeMillis() / 1_000L
    return when (val age = RelativeAge.between(now, unixSeconds)) {
        RelativeAge.JustNow -> stringResource(R.string.agents_active_just_now)
        is RelativeAge.Minutes -> pluralStringResource(R.plurals.agents_active_minutes, age.count, age.count)
        is RelativeAge.Hours -> pluralStringResource(R.plurals.agents_active_hours, age.count, age.count)
        is RelativeAge.Days -> pluralStringResource(R.plurals.agents_active_days, age.count, age.count)
    }
}
