package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import pl.dmq.peering.ui.theme.KeyShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** What the Shortcuts panel sends and edits. */
class ShortcutsActions(
    val onKey: (keyCode: Int, modifiers: Long) -> Unit,
    val onTopRowAction: (keyCode: Int) -> Unit,
    val onModifierPress: (StickyModifier) -> Unit,
    val onModifierLift: (StickyModifier) -> Unit,
    val onCombo: (keyCode: Int) -> Unit,
    val onDelete: () -> Unit,
    val onEnter: () -> Unit,
    val onEditMacros: () -> Unit,
)

/** What the panel shows. [typed] is the line being typed while the keyboard is up, else empty. */
class ShortcutsContent(
    val profile: ApplicationProfile?,
    val suggestions: List<SuggestedKey>,
    val macros: List<Macro>,
    val latches: Map<StickyModifier, ModifierLatch>,
    val typed: String,
    val windowsHost: Boolean,
)

/**
 * The Shortcuts panel: the typed line, the sets of keys (swapped for the combo picker while a modifier is down), the
 * modifiers, and Escape, Tab, Delete, Return and the arrows.
 */
@Composable
fun ShortcutsPanel(content: ShortcutsContent, actions: ShortcutsActions, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth().padding(10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (content.typed.isNotEmpty()) TypedPreview(content.typed)
        val latched = content.latches.filterValues { it != ModifierLatch.OFF }.keys
        if (latched.isEmpty()) ShortcutSets(content, actions) else ComboKeyPicker(latched, actions.onCombo)
        ModifierBar(content.latches, content.windowsHost, actions.onModifierPress, actions.onModifierLift)
        ArrowCluster(actions)
    }
}

/** One line that keeps its end in view, where the latest characters are. */
@Composable
private fun TypedPreview(text: String) {
    Box(Modifier.fillMaxWidth().clip(KeyShape).background(PeeringColors.ink.copy(alpha = 0.1f)).padding(horizontal = 12.dp, vertical = 6.dp)) {
        Row(Modifier.horizontalScroll(rememberScrollState(), enabled = false, reverseScrolling = true)) {
            Text(text, style = PeeringText.footnote.copy(fontFamily = FontFamily.Monospace), color = PeeringColors.ink, maxLines = 1, softWrap = false)
        }
    }
}

private enum class ShortcutSet { APPLICATION, SUGGESTED, MACROS, FUNCTION_KEYS }

@Composable
private fun ShortcutSets(content: ShortcutsContent, actions: ShortcutsActions) {
    var chosen by rememberSaveable { mutableStateOf<ShortcutSet?>(null) }
    val sets = listOfNotNull(
        ShortcutSet.APPLICATION.takeIf { content.profile != null },
        ShortcutSet.SUGGESTED.takeIf { content.suggestions.isNotEmpty() },
        ShortcutSet.MACROS,
        ShortcutSet.FUNCTION_KEYS,
    )
    val shown = chosen?.takeIf { it in sets } ?: if (content.profile != null) ShortcutSet.APPLICATION else ShortcutSet.MACROS
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SetPicker(sets.map { it to setTitle(it, content.profile) }, shown) { chosen = it }
        Column(Modifier.heightIn(max = SETS_MAX_HEIGHT).verticalScroll(rememberScrollState())) {
            when (shown) {
                ShortcutSet.APPLICATION -> content.profile?.let { ApplicationKeys(it, actions) }
                ShortcutSet.SUGGESTED -> SuggestedKeys(content.suggestions, actions)
                ShortcutSet.MACROS -> MacroChips(content.macros, actions)
                ShortcutSet.FUNCTION_KEYS -> FunctionKeyGrid(actions)
            }
        }
        Box(Modifier.fillMaxWidth().height(0.5.dp).background(Color.White.copy(alpha = 0.12f)))
    }
}

/** The phone's segmented control: a track with the chosen set lifted on it. */
@Composable
private fun <T> SetPicker(items: List<Pair<T, String>>, selected: T, onSelect: (T) -> Unit) {
    Row(Modifier.fillMaxWidth().height(32.dp).clip(PillShape).background(PeeringColors.ink.copy(alpha = 0.1f)).padding(2.dp)) {
        items.forEach { (item, title) ->
            val on = item == selected
            Box(
                Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .clip(PillShape)
                    .background(if (on) PeeringColors.ink.copy(alpha = 0.16f) else Color.Transparent)
                    .tappable({ onSelect(item) })
                    .semantics { this.selected = on },
                contentAlignment = Alignment.Center,
            ) {
                Text(title, style = PeeringText.subheadline, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(horizontal = 4.dp))
            }
        }
    }
}

@Composable
private fun setTitle(set: ShortcutSet, profile: ApplicationProfile?): String = when (set) {
    ShortcutSet.APPLICATION -> profile?.name.orEmpty()
    ShortcutSet.SUGGESTED -> stringResource(R.string.shortcuts_panel_suggested)
    ShortcutSet.MACROS -> stringResource(R.string.remote_shortcuts_set)
    ShortcutSet.FUNCTION_KEYS -> stringResource(R.string.remote_shortcuts_function_keys)
}

private val SETS_MAX_HEIGHT = 208.dp
