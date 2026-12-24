package pl.dmq.peering.feature.remote

import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** What a rail's buttons measure, so one button serves the dock held upright and the roomier rails beside a landscape picture. */
internal class RailMetrics(val buttonHeight: Dp, val iconSize: Dp, val captionSize: TextUnit) {
    companion object {
        val standard = RailMetrics(62.dp, 23.dp, 10.sp)

        /** Landscape rails sit at the edge under a thumb, 54 wide with an icon's concentric corner. */
        val roomy = RailMetrics(56.dp, 21.dp, 10.sp)
    }
}

internal val LocalRailMetrics = compositionLocalOf { RailMetrics.standard }
