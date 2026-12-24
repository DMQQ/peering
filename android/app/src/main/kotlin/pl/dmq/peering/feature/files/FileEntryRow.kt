package pl.dmq.peering.feature.files

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.foundation.shape.CircleShape
import pl.dmq.peering.feature.terminal.railPress
import androidx.compose.material.icons.outlined.NorthWest
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import pl.dmq.peering.ui.kit.pressFeedback
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.localizedDate
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.FileTileShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The second line of a row, or of a peek's card: plain words for everyone, or a shell's mode bits, size and date. */
@Composable
internal fun rowDetail(row: FileRowUi, plain: Boolean): FileRowDetail {
    val words = FileRowDetail.KindWords(
        symlink = stringResource(R.string.files_kind_symlink),
        folder = stringResource(R.string.files_kind_folder),
        file = stringResource(R.string.files_kind_file),
    )
    val plainWords = FileRowDetail.PlainWords(
        alias = stringResource(R.string.files_alias),
        folder = stringResource(R.string.files_plain_folder),
        empty = stringResource(R.string.files_empty_file),
    )
    return remember(row.entry, row.modifiedEpochMillis, words, plainWords, plain) {
        val date = row.modifiedEpochMillis?.let(::localizedDate)
        if (plain) FileRowDetail.plain(row.entry, date, plainWords) else FileRowDetail.of(row.entry, date, words)
    }
}

/**
 * One entry of a folder, laid out as the iPhone's file row: a 28 point rounded tile, the name in subheadline medium, the
 * mode and size and date under it, and a chevron. A tap opens it, or toggles it while a selection is going; a long press
 * starts one.
 */
@Composable
fun FileEntryRow(
    row: FileRowUi,
    plain: Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    modifier: Modifier = Modifier,
    onRun: (() -> Unit)? = null,
) {
    FileRowFrame(
        icon = if (row.isSelected) AppIcons.check else row.kind.icon,
        tint = if (row.isSelected) PeeringColors.accent else row.kind.tint,
        title = row.name,
        detail = rowDetail(row, plain),
        onRun = onRun,
        isSelected = row.isSelected,
        onClick = onClick,
        onLongClick = onLongClick,
        modifier = modifier,
    )
}

/** The row that climbs one level, drawn like the iPhone's ".." entry. */
@Composable
fun UpRow(onClick: () -> Unit, modifier: Modifier = Modifier) {
    FileRowFrame(
        icon = Icons.Outlined.NorthWest,
        tint = PeeringColors.ink,
        title = "..",
        detail = null,
        subtitle = stringResource(R.string.files_up_one_level),
        monospacedTitle = true,
        showsChevron = false,
        onClick = onClick,
        onLongClick = null,
        modifier = modifier,
    )
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun FileRowFrame(
    icon: ImageVector,
    tint: Color,
    title: String,
    detail: FileRowDetail?,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)?,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    isSelected: Boolean = false,
    monospacedTitle: Boolean = false,
    showsChevron: Boolean = true,
    onRun: (() -> Unit)? = null,
) {
    val source = remember { MutableInteractionSource() }
    Row(
        modifier = modifier
            .fillMaxWidth()
            .pressFeedback(source, scale = 1f)
            .background(if (isSelected) PeeringColors.selectedIndicator.copy(alpha = 0.5f) else Color.Transparent)
            .combinedClickable(interactionSource = source, indication = null, role = Role.Button, onClick = onClick, onLongClick = onLongClick)
            .padding(horizontal = 16.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(11.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Tile(icon, tint)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                title,
                style = PeeringText.subheadlineMedium.let { if (monospacedTitle) it.copy(fontFamily = FontFamily.Monospace) else it },
                color = PeeringColors.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (detail != null) {
                Text(detailText(detail), style = PeeringText.caption, color = PeeringColors.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            } else if (subtitle != null) {
                Text(subtitle, style = PeeringText.caption, color = PeeringColors.muted, maxLines = 1)
            }
        }
        if (showsChevron) {
            Icon(AppIcons.chevronRight, contentDescription = null, tint = PeeringColors.tertiary, modifier = Modifier.size(16.dp))
        }
        onRun?.let { RunButton(title, it) }
    }
}

@Composable
private fun Tile(icon: ImageVector, tint: Color) {
    Box(
        modifier = Modifier.size(28.dp).background(tint.copy(alpha = TILE_ALPHA), FileTileShape),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(15.dp))
    }
}

@Composable
private fun RunButton(name: String, onRun: () -> Unit) {
    Box(
        Modifier.size(32.dp).railPress(onRun, scale = 0.9f).background(PeeringColors.accent.copy(alpha = TILE_ALPHA), CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Icon(Icons.Filled.PlayArrow, contentDescription = stringResource(R.string.files_run_named, name), tint = PeeringColors.accent, modifier = Modifier.size(16.dp))
    }
}

private fun detailText(detail: FileRowDetail) = buildAnnotatedString {
    if (detail.mode.isNotEmpty()) {
        withStyle(SpanStyle(fontFamily = FontFamily.Monospace, fontSize = 11.sp)) { append(detail.mode) }
    }
    append(detail.rest)
}

private const val TILE_ALPHA = 0.14f
