package pl.dmq.peering.feature.files

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.SaveAlt
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.outlined.SwapVert
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.feature.terminal.railPress
import pl.dmq.peering.session.files.FolderArrangement
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuDivider
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** Two filters and an order above the rows. They scroll away with the list. */
@Composable
internal fun FileArrangeRow(arrangement: FolderArrangement, onChange: (FolderArrangement) -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier.padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Chip(stringResource(R.string.files_today), Icons.Outlined.Schedule, arrangement.modifiedToday) {
            onChange(arrangement.copy(modifiedToday = !arrangement.modifiedToday))
        }
        Chip(stringResource(R.string.files_large), Icons.Outlined.SaveAlt, arrangement.largeOnly) {
            onChange(arrangement.copy(largeOnly = !arrangement.largeOnly))
        }
        Spacer(Modifier.weight(1f))
        SortButton(arrangement, onChange)
    }
}

@Composable
private fun Chip(title: String, icon: ImageVector, isOn: Boolean, onClick: () -> Unit) {
    val tint by animateColorAsState(if (isOn) PeeringColors.accent else PeeringColors.ink.copy(alpha = 0.75f), tween(ANIMATION_MILLIS), label = "chipInk")
    val fill by animateColorAsState(
        if (isOn) PeeringColors.accent.copy(alpha = 0.18f) else PeeringColors.ink.copy(alpha = 0.07f),
        tween(ANIMATION_MILLIS),
        label = "chipFill",
    )
    Row(
        Modifier.height(32.dp).railPress(onClick, scale = 0.96f).background(fill, PillShape).padding(horizontal = 12.dp)
            .semantics { selected = isOn },
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(15.dp))
        Text(title, style = PeeringText.footnoteMedium.copy(fontSize = 13.sp), color = tint, maxLines = 1)
    }
}

@Composable
private fun SortButton(arrangement: FolderArrangement, onChange: (FolderArrangement) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val isDefault = arrangement.order == FolderArrangement.Order.NAME && !arrangement.descending
    Box {
        Box(
            Modifier.size(width = 40.dp, height = 32.dp).railPress({ open = true }, scale = 0.96f)
                .background(PeeringColors.ink.copy(alpha = 0.07f), PillShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                Icons.Outlined.SwapVert,
                contentDescription = stringResource(R.string.files_sort),
                tint = if (isDefault) PeeringColors.ink.copy(alpha = 0.75f) else PeeringColors.accent,
                modifier = Modifier.size(17.dp),
            )
        }
        PeeringMenu(expanded = open, onDismiss = { open = false }) {
            FolderArrangement.Order.entries.forEach { order ->
                PeeringMenuItem(
                    title = stringResource(orderLabel(order)),
                    selected = order == arrangement.order,
                    onClick = { open = false; onChange(arrangement.copy(order = order)) },
                )
            }
            PeeringMenuDivider()
            listOf(false to R.string.files_sort_ascending, true to R.string.files_sort_descending).forEach { (descending, label) ->
                PeeringMenuItem(
                    title = stringResource(label),
                    selected = descending == arrangement.descending,
                    onClick = { open = false; onChange(arrangement.copy(descending = descending)) },
                )
            }
        }
    }
}

private fun orderLabel(order: FolderArrangement.Order): Int = when (order) {
    FolderArrangement.Order.NAME -> R.string.files_sort_name
    FolderArrangement.Order.MODIFIED -> R.string.files_sort_modified
    FolderArrangement.Order.SIZE -> R.string.files_sort_size
    FolderArrangement.Order.KIND -> R.string.files_sort_kind
}

private const val ANIMATION_MILLIS = 150
