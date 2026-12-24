package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.ChipKeyShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** A key chip: [content] is its face and [description] what is spoken for it. */
internal class KeyChip(
    val id: String,
    val content: @Composable () -> Unit,
    val description: String,
    val isOn: Boolean = false,
    val onClick: () -> Unit,
)

@Composable
internal fun ApplicationKeys(profile: ApplicationProfile, actions: ShortcutsActions) {
    KeyChipGrid(
        profile.actions.map { action ->
            KeyChip(action.id, { LabelledKey(action.title, action.label) }, action.detail) {
                actions.onKey(action.keyCode, action.modifiers)
            }
        },
    )
}

/** The keystroke, and under it what it does. */
@Composable
private fun LabelledKey(keys: String, caption: String) {
    Column(Modifier.padding(horizontal = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(keys, style = CHIP_TEXT.copy(fontSize = 14.sp), color = PeeringColors.ink, maxLines = 1)
        Text(caption, style = CHIP_TEXT.copy(fontSize = 9.sp), color = PeeringColors.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
internal fun MacroChips(macros: List<Macro>, actions: ShortcutsActions) {
    val edit = stringResource(R.string.remote_macros_edit)
    KeyChipGrid(
        macros.map { macro ->
            KeyChip(macro.id, { Text(macro.title, style = CHIP_TEXT, color = PeeringColors.ink, maxLines = 1) }, macro.title) {
                actions.onKey(macro.keyCode, macro.modifiers)
            }
        } + KeyChip("edit", { Icon(AppIcons.tune, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(20.dp)) }, edit, onClick = actions.onEditMacros),
    )
}

/** Chips in equal columns as many as fit at 76 dp, wrapping to rows. */
@Composable
internal fun KeyChipGrid(chips: List<KeyChip>) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val columns = ((maxWidth + GAP) / (MIN_CHIP_WIDTH + GAP)).toInt().coerceAtLeast(1)
        Column(verticalArrangement = Arrangement.spacedBy(GAP)) {
            chips.chunked(columns).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(GAP)) {
                    row.forEach { chip -> ChipCell(chip, Modifier.weight(1f)) }
                    repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

@Composable
private fun ChipCell(chip: KeyChip, modifier: Modifier) {
    Box(
        modifier
            .heightIn(min = 44.dp)
            .clip(ChipKeyShape)
            .background(if (chip.isOn) PeeringColors.accent else PeeringColors.ink.copy(alpha = 0.1f))
            .tappable(chip.onClick)
            .semantics {
                contentDescription = chip.description
                if (chip.isOn) selected = true
            },
        contentAlignment = Alignment.Center,
    ) { chip.content() }
}

internal val CHIP_TEXT = PeeringText.subheadlineMedium
private val GAP = 8.dp
private val MIN_CHIP_WIDTH = 76.dp
