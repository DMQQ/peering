package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.Undo
import androidx.compose.material.icons.outlined.DisabledByDefault
import androidx.compose.material.icons.outlined.LibraryAdd
import androidx.compose.material.icons.outlined.Save
import androidx.compose.material.icons.outlined.SelectAll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.shortcuts.ShortcutSuggestions
import pl.dmq.peering.session.screen.shortcuts.SuggestionContext
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.wire.Modifiers

/** One key press the Suggested set offers. */
class SuggestedKey(val id: String, val title: String, val icon: ImageVector, val keyCode: Int, val modifiers: Long)

private class GeneralKey(val titleRes: Int, val icon: ImageVector, val keyCode: Int)

private val GENERAL: Map<String, GeneralKey>
    get() = mapOf(
        "general.copy" to GeneralKey(R.string.shortcuts_panel_copy, AppIcons.copy, 8),
        "general.paste" to GeneralKey(R.string.shortcuts_panel_paste, SessionIcons.clipboard, 9),
        "general.undo" to GeneralKey(R.string.shortcuts_panel_undo, Icons.AutoMirrored.Outlined.Undo, 6),
        "general.selectall" to GeneralKey(R.string.shortcuts_panel_select_all, Icons.Outlined.SelectAll, 0),
        "general.save" to GeneralKey(R.string.shortcuts_panel_save, Icons.Outlined.Save, 1),
        "general.find" to GeneralKey(R.string.shortcuts_panel_find, SessionIcons.search, 3),
        "general.newtab" to GeneralKey(R.string.shortcuts_panel_new_tab, Icons.Outlined.LibraryAdd, 17),
        "general.close" to GeneralKey(R.string.shortcuts_panel_close, Icons.Outlined.DisabledByDefault, 13),
    )

/** The keys to suggest for [context], none without one. */
@Composable
internal fun suggestedKeys(context: SuggestionContext?): List<SuggestedKey> {
    if (context == null) return emptyList()
    val own = ApplicationProfiles.forBundle(context.bundleId)?.actions.orEmpty().associateBy { it.id }
    val general = GENERAL
    return ShortcutSuggestions.ids(own.keys.toList(), context.isTyping).mapNotNull { id ->
        own[id]?.let { SuggestedKey(id, it.label, AppIcons.command, it.keyCode, it.modifiers) }
            ?: general[id]?.let { SuggestedKey(id, stringResource(it.titleRes), it.icon, it.keyCode, Modifiers.COMMAND) }
    }
}

@Composable
internal fun SuggestedKeys(keys: List<SuggestedKey>, actions: ShortcutsActions) {
    KeyChipGrid(
        keys.map { key ->
            KeyChip(
                key.id,
                {
                    Column(Modifier.padding(horizontal = 8.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Icon(key.icon, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(16.dp))
                        Text(key.title, style = CHIP_TEXT.copy(fontSize = 9.sp), color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                },
                key.title,
            ) { actions.onKey(key.keyCode, key.modifiers) }
        },
    )
}
