package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import pl.dmq.peering.ui.theme.KeyShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.shortcuts.ComboKeys
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** The keys that finish a combo while a modifier is down, so Shift Cmd 4 needs no phone keyboard. */
@Composable
internal fun ComboKeyPicker(latched: Set<StickyModifier>, onCombo: (keyCode: Int) -> Unit) {
    val marks = MODIFIER_ORDER.filter { it in latched }.joinToString("") { it.mark() }
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(
            Modifier.fillMaxWidth().clip(PillShape).background(PeeringColors.ink.copy(alpha = 0.1f)).padding(horizontal = 12.dp, vertical = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(marks, style = PeeringText.body.copy(fontSize = 22.sp), color = PeeringColors.ink)
            Text(stringResource(R.string.shortcuts_panel_next_key), style = PeeringText.subheadlineMedium, color = PeeringColors.muted)
        }
        ComboGrid(ComboKeys.all.map { it.label to it.keyCode }, columns = 10, marks, onCombo)
        ComboGrid(FunctionKey.entries.map { it.name to it.macKeyCode }, columns = 6, marks, onCombo)
    }
}

/** Rows of [columns] equal cells; the space bar takes two. */
@Composable
private fun ComboGrid(keys: List<Pair<String, Int>>, columns: Int, marks: String, onCombo: (Int) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(GAP)) {
        keys.chunked(columns).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(GAP)) {
                row.forEach { (label, keyCode) ->
                    ComboKey(label, "$marks $label", Modifier.weight(cells(label).toFloat())) { onCombo(keyCode) }
                }
                val spare = columns - row.fold(0) { used, key -> used + cells(key.first) }
                if (spare > 0) Spacer(Modifier.weight(spare.toFloat()))
            }
        }
    }
}

private fun cells(label: String): Int = if (label == "space") 2 else 1

@Composable
private fun ComboKey(label: String, description: String, modifier: Modifier, onClick: () -> Unit) {
    Box(
        modifier
            .heightIn(min = 34.dp)
            .clip(KeyShape)
            .background(PeeringColors.ink.copy(alpha = 0.1f))
            .tappable(onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        Text(label, style = PeeringText.subheadlineMedium.copy(fontSize = if (label.length > 1) 12.sp else 15.sp), color = PeeringColors.ink, maxLines = 1, softWrap = false)
    }
}

private val GAP = 5.dp
