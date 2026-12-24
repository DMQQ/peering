package pl.dmq.peering.feature.settings.dock

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.dock.DockButton
import pl.dmq.peering.session.screen.dock.DockLayout
import pl.dmq.peering.session.screen.dock.moved
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.ControlIcon
import pl.dmq.peering.ui.kit.ControlLink
import pl.dmq.peering.ui.kit.ControlsCard
import pl.dmq.peering.ui.kit.PeeringSwitch
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** Every button the dock can hold, in the person's order, each with a switch; their own shortcuts can be deleted. */
@Composable
internal fun DockButtonsCard(layout: DockLayout, onChange: ((DockLayout) -> DockLayout) -> Unit, onAddShortcut: () -> Unit) {
    ControlsCard(stringResource(R.string.dock_editor_buttons)) {
        val ids = layout.ordered(DockButton.ids)
        ReorderColumn(ids, id = { it }, onMove = { from, to -> onChange { it.reordered(ids.moved(from, to)) } }) { id ->
            val button = DockButton.fromId(id)
            val shortcut = layout.shortcut(id)
            val title = button?.let { stringResource(it.titleRes) } ?: shortcut?.label ?: id
            DockRow(title, button?.icon ?: AppIcons.command) {
                if (shortcut != null) DeleteButton(title) { onChange { it.removingShortcut(id) } }
                PeeringSwitch(
                    checked = id !in layout.hidden,
                    onCheckedChange = { shown -> onChange { it.withShown(shown, id) } },
                    modifier = Modifier.semantics { contentDescription = title },
                )
            }
        }
        ControlLink(stringResource(R.string.dock_editor_add_shortcut), SessionIcons.add, onAddShortcut)
    }
}

@Composable
internal fun DockRow(title: String, icon: ImageVector?, trailing: @Composable () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) {
            ControlIcon(icon)
            Spacer(Modifier.width(11.dp))
        }
        Text(
            title,
            style = PeeringText.subheadlineMedium,
            color = PeeringColors.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        trailing()
    }
}

@Composable
internal fun DeleteButton(subject: String, onClick: () -> Unit) {
    val description = stringResource(R.string.dock_editor_delete) + " " + subject
    Icon(
        AppIcons.delete,
        contentDescription = description,
        tint = PeeringColors.danger,
        modifier = Modifier.tappable(onClick).padding(10.dp).size(20.dp),
    )
}
