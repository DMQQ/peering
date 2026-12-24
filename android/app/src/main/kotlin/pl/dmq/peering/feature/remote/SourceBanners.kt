package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.KeyShape
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

private val BANNER_HEIGHT = 92.dp

/** The way in, before any mosaic has been built this session. */
@Composable
internal fun RowScope.MosaicBanner(onClick: () -> Unit) {
    Row(
        Modifier.weight(1f).heightIn(min = BANNER_HEIGHT).banner().tappable(onClick).padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        MosaicDrawing()
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(stringResource(R.string.mosaic_title), style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
            Text(stringResource(R.string.mosaic_subtitle), style = PeeringText.caption, color = PeeringColors.muted)
        }
    }
}

/** Asks for the first virtual display; once one exists its section has the add tile. */
@Composable
internal fun DisplayBanner(add: VirtualDisplayAdd) {
    val label = stringResource(R.string.sources_add_virtual_display)
    Column(
        Modifier.heightIn(min = BANNER_HEIGHT).banner().tappable(add.start, enabled = !add.busy).padding(14.dp)
            .semantics { contentDescription = label },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp)) {
            MiniScreen(54.dp, 36.dp) {
                if (add.busy) {
                    PeeringSpinner(size = 18.dp, color = PeeringColors.muted)
                } else {
                    Icon(SessionIcons.add, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(16.dp))
                }
            }
            Box(Modifier.size(20.dp, 3.dp).background(PeeringColors.ink.copy(alpha = 0.28f), CircleShape))
        }
        Text(stringResource(R.string.sources_display), style = PeeringText.caption, color = PeeringColors.ink)
    }
}

@Composable
private fun Modifier.banner(): Modifier = clip(peeringShapes.medium).background(PeeringColors.surface)

@Composable
private fun MiniScreen(width: Dp, height: Dp, content: @Composable () -> Unit) {
    val shape = peeringShapes.extraSmall
    Box(
        Modifier.size(width, height)
            .background(PeeringColors.ink.copy(alpha = 0.05f), shape)
            .border(1.5.dp, PeeringColors.ink.copy(alpha = 0.28f), shape),
        contentAlignment = Alignment.Center,
    ) { content() }
}

/** Four windows tiled into one screen, the first with the dots of a title bar. */
@Composable
private fun MosaicDrawing() {
    MiniScreen(92.dp, 60.dp) {
        Column(Modifier.fillMaxSize().padding(4.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            listOf(listOf(0.26f, 0.14f), listOf(0.14f, 0.22f)).forEachIndexed { row, tones ->
                Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                    tones.forEachIndexed { column, tone ->
                        Box(Modifier.weight(1f).fillMaxSize().background(PeeringColors.ink.copy(alpha = tone), KeyShape)) {
                            if (row == 0 && column == 0) TitleDots()
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun TitleDots() {
    Row(Modifier.padding(4.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        repeat(3) { Box(Modifier.size(3.dp).background(PeeringColors.ink.copy(alpha = 0.55f), CircleShape)) }
    }
}
