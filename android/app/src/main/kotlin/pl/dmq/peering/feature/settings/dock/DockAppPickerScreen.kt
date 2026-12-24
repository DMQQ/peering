package pl.dmq.peering.feature.settings.dock

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.dock.DockAppChoices
import pl.dmq.peering.session.screen.dock.DockLayout
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SearchField
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringBackdrop

/** The computer's apps, ticked for the ones that go in the dock. The list is the computer's, so it needs a connection. */
@Composable
internal fun DockAppPickerScreen(
    apps: List<DockLayout.PinnedApp>,
    picked: List<DockLayout.PinnedApp>,
    onToggle: (DockLayout.PinnedApp) -> Unit,
    modifier: Modifier = Modifier,
) {
    var query by rememberSaveable { mutableStateOf("") }
    val shown = DockAppChoices.of(apps, query)
    val ticked = picked.map { it.bundleIdentifier }.toSet()
    Column(modifier.fillMaxSize().peeringBackdrop().padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(
            stringResource(R.string.dock_editor_choose_apps),
            style = PeeringText.display(size = 28f, tracking = -0.8f),
            color = PeeringColors.ink,
            modifier = Modifier.padding(top = 16.dp),
        )
        SearchField(query, { query = it }, stringResource(R.string.dock_editor_search))
        if (shown.isEmpty() && query.isEmpty()) {
            Text(
                stringResource(R.string.dock_editor_connect),
                style = PeeringText.subheadline,
                color = PeeringColors.muted,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().padding(vertical = 48.dp),
            )
        }
        LazyColumn(Modifier.fillMaxSize()) {
            items(shown, key = { it.bundleIdentifier }) { app -> AppRow(app.title, app.bundleIdentifier in ticked) { onToggle(app) } }
        }
    }
}

@Composable
private fun AppRow(title: String, isPicked: Boolean, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().tappable(onClick).semantics { selected = isPicked }.heightIn(min = 48.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = PeeringText.body, color = PeeringColors.ink, modifier = Modifier.weight(1f))
        Spacer(Modifier.size(8.dp))
        if (isPicked) Icon(AppIcons.check, contentDescription = null, tint = PeeringColors.accent, modifier = Modifier.size(20.dp))
    }
}
