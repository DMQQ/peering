package pl.dmq.peering.feature.remote.search

import pl.dmq.peering.ui.theme.FileTileShape
import pl.dmq.peering.ui.theme.ControlTileShape
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.session.screen.search.SearchEntry
import pl.dmq.peering.ui.kit.rememberDecodedBitmap
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.wire.fromBase64

/** [lit] marks the row under a sliding finger. */
@Composable
internal fun SearchRow(entry: SearchEntry, lit: Boolean, onPick: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier
            .fillMaxWidth()
            .clip(ControlTileShape)
            .background(if (lit) PeeringColors.ink.copy(alpha = 0.12f) else PeeringColors.ink.copy(alpha = 0f))
            .tappable(onPick)
            .heightIn(min = 44.dp)
            .padding(horizontal = 14.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        SearchIcon(entry, size = 30, tiled = true)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Text(entry.item.title, style = PeeringText.body, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            entry.item.subtitle?.takeIf { it.isNotEmpty() }?.let {
                Text(it, style = PeeringText.caption, color = PeeringColors.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

/** The entry's own picture, or its mark, on a tile when [tiled]. */
@Composable
internal fun SearchIcon(entry: SearchEntry, size: Int, tiled: Boolean) {
    val data = entry.iconData
    val bitmap by rememberDecodedBitmap(data?.let { "icon:${it.hashCode()}" }) { data?.fromBase64() }
    val picture = bitmap
    if (picture != null) {
        Image(picture, contentDescription = null, modifier = Modifier.size(size.dp))
        return
    }
    val tile = if (tiled) PeeringColors.ink.copy(alpha = 0.1f) else PeeringColors.ink.copy(alpha = 0f)
    Box(Modifier.size(size.dp).clip(FileTileShape).background(tile), contentAlignment = Alignment.Center) {
        Icon(entry.symbol.icon(), contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(18.dp))
    }
}
