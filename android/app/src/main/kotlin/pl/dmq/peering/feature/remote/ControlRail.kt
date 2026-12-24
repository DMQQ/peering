package pl.dmq.peering.feature.remote

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.blockTouches
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.RailShape

/** A landscape column of rail buttons that scrolls when it does not fit, fading the end with more beyond it under a chevron. */
@Composable
internal fun ControlRail(maxHeight: Dp, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val scroll = rememberScrollState()
    Box(modifier.width(ChromeMetrics.panelWidth).heightIn(max = maxHeight).sessionSurface(RailShape).blockTouches()) {
        Column(
            Modifier.fadedEnds(scroll).verticalScroll(scroll).padding(ChromeMetrics.railPadding),
            verticalArrangement = Arrangement.spacedBy(ChromeMetrics.buttonGap),
        ) { content() }
        if (scroll.canScrollBackward) RailChevron(-90f, Modifier.align(Alignment.TopCenter))
        if (scroll.canScrollForward) RailChevron(90f, Modifier.align(Alignment.BottomCenter))
    }
}

@Composable
private fun RailChevron(degrees: Float, modifier: Modifier) {
    Icon(AppIcons.chevronRight, contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.92f), modifier = modifier.padding(3.dp).size(14.dp).rotate(degrees))
}

private fun Modifier.fadedEnds(scroll: ScrollState): Modifier = graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
    .drawWithContent {
        drawContent()
        val fade = 30.dp.toPx()
        val ink = PeeringColors.onInk
        val faint = ink.copy(alpha = 0.05f)
        if (scroll.canScrollBackward) {
            drawRect(Brush.verticalGradient(listOf(faint, ink), startY = 0f, endY = fade), blendMode = BlendMode.DstIn)
        }
        if (scroll.canScrollForward) {
            drawRect(Brush.verticalGradient(listOf(ink, faint), startY = size.height - fade, endY = size.height), blendMode = BlendMode.DstIn)
        }
    }
