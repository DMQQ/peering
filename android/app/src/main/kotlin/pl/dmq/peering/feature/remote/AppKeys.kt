package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Box
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.Undo
import androidx.compose.material.icons.outlined.PlayArrow
import androidx.compose.material.icons.outlined.Stop
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.shortcuts.SideKeys
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.wire.Modifiers

private const val APP_KEY_COUNT = 3

/** Return, then the frontmost app's own key and its shortcuts. A long press on any of them offers Back. */
@Composable
internal fun AppKeys(state: ChromeState, handlers: ChromeHandlers) {
    RailButton(SessionIcons.enter, stringResource(R.string.dock_return), handlers.keyboardKeys.onEnter)
    val back = SuggestedKey("side.back", stringResource(R.string.session_back), Icons.AutoMirrored.Outlined.ArrowBack, 123, Modifiers.COMMAND)
    val own = when (SideKeys.kind(state.bundleId)) {
        SideKeys.Kind.PLAYS -> SuggestedKey("side.playpause", stringResource(R.string.session_play), Icons.Outlined.PlayArrow, 49, 0L)
        SideKeys.Kind.EDITS -> SuggestedKey("side.undo", stringResource(R.string.shortcuts_panel_undo), Icons.AutoMirrored.Outlined.Undo, 6, Modifiers.COMMAND)
        SideKeys.Kind.TERMINAL -> SuggestedKey("side.interrupt", stringResource(R.string.session_stop), Icons.Outlined.Stop, 8, Modifiers.CONTROL)
        SideKeys.Kind.NAVIGATES, null -> back
    }
    val others = suggestedKeys(state.suggestion)
    SideKeys.orbit(own, others, APP_KEY_COUNT) { it.keyCode to it.modifiers }.forEach { key ->
        var menu by remember { mutableStateOf(false) }
        Box {
            RailButton(key.icon, key.title, { handlers.onKey(key.keyCode, key.modifiers) }, Modifier, onLongClick = { menu = true })
            PeeringMenu(expanded = menu, onDismiss = { menu = false }) {
                PeeringMenuItem(title = back.title, icon = back.icon, onClick = {
                    menu = false
                    handlers.onKey(back.keyCode, back.modifiers)
                })
            }
        }
    }
}
