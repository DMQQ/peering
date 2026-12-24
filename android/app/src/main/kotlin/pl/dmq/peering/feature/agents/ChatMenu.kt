package pl.dmq.peering.feature.agents

import androidx.compose.foundation.layout.Box
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.session.agent.AgentModelName
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuDivider
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.wire.AgentPermissionMode

/** What the chat's menu can ask for. [preview] is null where the web preview is not offered. */
data class ChatMenuActions(
    val setModel: (String?) -> Unit,
    val typeModel: () -> Unit,
    val setMode: (AgentPermissionMode) -> Unit,
    val usage: () -> Unit,
    val spendingCap: () -> Unit,
    val changes: () -> Unit,
    val preview: (() -> Unit)?,
    val rename: () -> Unit,
    val end: () -> Unit,
)

private enum class MenuPage { ROOT, MODEL, PERMISSIONS }

@Composable
internal fun ChatMenu(ui: ChatUi, actions: ChatMenuActions) {
    var open by remember { mutableStateOf(false) }
    var page by remember { mutableStateOf(MenuPage.ROOT) }
    Box {
        IconButton(onClick = {
            page = MenuPage.ROOT
            open = true
        }) {
            Icon(AppIcons.more, contentDescription = stringResource(R.string.agents_chat_options), tint = PeeringColors.ink)
        }
        val close = { open = false }
        PeeringMenu(open, close) {
            when (page) {
                MenuPage.ROOT -> RootPage(ui, actions, close) { page = it }
                MenuPage.MODEL -> ModelPage(ui, actions, close)
                MenuPage.PERMISSIONS -> PermissionsPage(ui, actions, close)
            }
        }
    }
}

@Composable
private fun RootPage(ui: ChatUi, actions: ChatMenuActions, close: () -> Unit, openPage: (MenuPage) -> Unit) {
    if (ui.offersModel) {
        val name = ui.model?.let(AgentModelName::short) ?: stringResource(R.string.agents_model_default)
        PeeringMenuItem(title = name, icon = AgentIcons.model, onClick = { openPage(MenuPage.MODEL) })
    }
    ui.mode?.let { mode ->
        PeeringMenuItem(title = stringResource(permissionTitle(mode)), icon = permissionIcon(mode), onClick = { openPage(MenuPage.PERMISSIONS) })
    }
    if (ui.offersModel || ui.mode != null) PeeringMenuDivider()
    Item(R.string.agents_usage_title, AgentIcons.usage, close, actions.usage)
    Item(R.string.agents_cap_title, AgentIcons.usage, close, actions.spendingCap)
    Item(R.string.changes_menu, AgentIcons.changes, close, actions.changes)
    actions.preview?.let { Item(R.string.preview_menu, AppIcons.globe, close, it) }
    Item(R.string.agents_rename, AppIcons.edit, close, actions.rename)
    PeeringMenuDivider()
    Item(R.string.agents_end_chat, AppIcons.close, close, actions.end, destructive = true)
}

@Composable
private fun ModelPage(ui: ChatUi, actions: ChatMenuActions, close: () -> Unit) {
    Item(R.string.agents_model_default, AgentIcons.model, close, { actions.setModel(null) })
    ui.modelChoices.forEach { name ->
        PeeringMenuItem(
            title = AgentModelName.short(name),
            icon = AppIcons.check.takeIf { AgentModelName.isCurrent(name, ui.model) },
            onClick = {
                close()
                actions.setModel(name)
            },
        )
    }
    PeeringMenuDivider()
    Item(R.string.agents_model_custom, AppIcons.edit, close, actions.typeModel)
}

@Composable
private fun PermissionsPage(ui: ChatUi, actions: ChatMenuActions, close: () -> Unit) {
    ui.permissionModes.forEach { mode ->
        PeeringMenuItem(
            title = stringResource(permissionTitle(mode)),
            supporting = stringResource(permissionDetail(PermissionModeCopy.detail(mode, ui.agentID))),
            icon = if (mode == ui.mode) AppIcons.check else permissionIcon(mode),
            onClick = {
                close()
                actions.setMode(mode)
            },
        )
    }
}

@Composable
private fun Item(title: Int, icon: ImageVector, close: () -> Unit, onSelect: () -> Unit, destructive: Boolean = false) {
    PeeringMenuItem(
        title = stringResource(title),
        icon = icon,
        destructive = destructive,
        onClick = {
            close()
            onSelect()
        },
    )
}
