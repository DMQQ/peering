package pl.dmq.peering.feature.connect

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.unit.dp

/** One notice takes the width; several page sideways, the next one peeking. */
@Composable
internal fun NoticePager(notices: List<@Composable () -> Unit>) {
    if (notices.size < 2) {
        notices.firstOrNull()?.invoke()
        return
    }
    val pages = rememberPagerState { notices.size }
    HorizontalPager(pages, pageSpacing = 10.dp, contentPadding = PaddingValues(end = 14.dp), verticalAlignment = Alignment.Top) { notices[it]() }
}
