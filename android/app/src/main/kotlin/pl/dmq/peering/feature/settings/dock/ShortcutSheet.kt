package pl.dmq.peering.feature.settings.dock

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.dock.DockKey
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.ControlPicker
import pl.dmq.peering.ui.kit.ControlToggle
import pl.dmq.peering.ui.kit.LinkButton
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.kit.PeeringTextField
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.wire.Modifiers

/** A name, the modifiers and the key of a new dock button. An empty name takes the chord. */
@Composable
internal fun ShortcutSheet(onDismiss: () -> Unit, onAdd: (label: String, keyCode: Int, modifiers: Modifiers) -> Unit) {
    var label by rememberSaveable { mutableStateOf("") }
    var keyCode by rememberSaveable { mutableIntStateOf(DockKey.DEFAULT_KEY_CODE) }
    var bits by rememberSaveable { mutableLongStateOf(Modifiers.COMMAND) }
    PeeringSheet(onDismiss, title = stringResource(R.string.dock_editor_new_shortcut), scrollable = true) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            PeeringTextField(label, { label = it }, stringResource(R.string.dock_editor_name), Modifier.fillMaxWidth())
            MODIFIERS.forEach { (title, bit) ->
                ControlToggle(title, AppIcons.command, bits and bit != 0L, { on -> bits = if (on) bits or bit else bits and bit.inv() })
            }
            ControlPicker(
                title = stringResource(R.string.dock_editor_key),
                icon = SessionIcons.keyboard,
                selected = DockKey.all.first { it.keyCode == keyCode },
                options = DockKey.all,
                optionTitle = { it.name },
                onSelect = { keyCode = it.keyCode },
            )
            Row(Modifier.fillMaxWidth(), Arrangement.End, Alignment.CenterVertically) {
                LinkButton(stringResource(R.string.dock_editor_cancel), onDismiss)
                LinkButton(stringResource(R.string.dock_editor_add), {
                    val modifiers = Modifiers(bits)
                    onAdd(label.ifEmpty { DockKey.chord(keyCode, modifiers) }, keyCode, modifiers)
                })
            }
        }
    }
}

/** The phone prints these names as they are in every language. */
private val MODIFIERS = listOf(
    "⌘ Command" to Modifiers.COMMAND,
    "⇧ Shift" to Modifiers.SHIFT,
    "⌥ Option" to Modifiers.OPTION,
    "⌃ Control" to Modifiers.CONTROL,
)
