package pl.dmq.peering.feature.remote

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.PeeringAlert
import pl.dmq.peering.wire.HostSettings
import pl.dmq.peering.wire.Modifiers

/** The questions the session screen asks before it does something it cannot take back, and the macro editor. */
@Composable
internal fun RemoteDialogs(
    model: RemoteModel,
    screen: SessionScreenState,
    actions: RemoteActions,
    customMacros: List<Macro>,
    hostName: String?,
) {
    if (screen.leaveAsked) {
        PeeringAlert(
            title = stringResource(R.string.remote_leave_title),
            message = stringResource(R.string.remote_leave_message, hostName ?: stringResource(R.string.remote_computer_fallback)),
            confirm = stringResource(R.string.remote_leave_confirm),
            onConfirm = {
                screen.leaveAsked = false
                model.onHubEntry(HubEntry.DISCONNECT)
            },
            cancel = stringResource(R.string.remote_leave_cancel),
            onCancel = { screen.leaveAsked = false },
            destructive = true,
        )
    }
    if (screen.quitAsked) QuitDialog(model.state.value.windowsHost, screen, actions)
    if (screen.sleepAsked) {
        PeeringAlert(
            title = stringResource(R.string.session_sleep_title),
            message = stringResource(R.string.session_sleep_message),
            confirm = stringResource(R.string.session_sleep),
            onConfirm = {
                screen.sleepAsked = false
                model.changeHostSettings(HostSettings(sleepNow = true))
            },
            cancel = stringResource(R.string.remote_leave_cancel),
            onCancel = { screen.sleepAsked = false },
            destructive = true,
        )
    }
    if (screen.macrosOpen) {
        MacroEditorSheet(
            custom = customMacros,
            onAdd = { macro -> model.macros.add(macro) },
            onRemove = { id -> model.macros.remove(id) },
            onDismiss = { screen.macrosOpen = false },
        )
    }
}

@Composable
private fun QuitDialog(windows: Boolean, screen: SessionScreenState, actions: RemoteActions) {
    PeeringAlert(
        title = stringResource(if (windows) R.string.notice_quit_title_windows else R.string.remote_quit_title),
        message = stringResource(if (windows) R.string.notice_quit_message_windows else R.string.remote_quit_message),
        confirm = stringResource(if (windows) R.string.notice_quit_send_windows else R.string.notice_quit_send_mac),
        onConfirm = {
            screen.quitAsked = false
            if (windows) actions.sendKey(F4_KEY, Modifiers.OPTION) else actions.sendKey(QUIT_KEY, Modifiers.COMMAND)
        },
        cancel = stringResource(R.string.remote_leave_cancel),
        onCancel = { screen.quitAsked = false },
        destructive = true,
    )
}

private const val QUIT_KEY = 12
private const val F4_KEY = 118
