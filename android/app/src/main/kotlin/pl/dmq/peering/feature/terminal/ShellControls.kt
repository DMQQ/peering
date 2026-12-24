package pl.dmq.peering.feature.terminal

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.Keyboard
import androidx.compose.material.icons.outlined.KeyboardCommandKey
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.coerceAtLeast
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.terminal.ShellTyping

internal enum class ShellPanel { KEYS, PORTS }

/** Whether the keyboard is up and which panel is pulled out of the dock. */
internal class ShellControlsState {
    var typing by mutableStateOf(false)
    var panel by mutableStateOf<ShellPanel?>(null)
}

/** The Ports button of a server's dock: its icon says how the forwards are doing. */
internal class ShellPorts(val icon: ImageVector, val content: @Composable () -> Unit)

/** What the controls need of a shell, on a Mac or a server. */
internal class ShellTarget(
    val isEnabled: Boolean,
    val isBrowsing: Boolean,
    val send: (String) -> Unit,
    /** A line finished by Return, or a quick command about to run. */
    val submitted: ((String) -> Unit)? = null,
    val toggleFiles: (() -> Unit)?,
    val newShell: (() -> Unit)? = null,
    val ports: ShellPorts? = null,
)

/**
 * What the two terminals share under their output: a dock with pull-up panels, and with the keyboard up a key strip
 * over it. Typing goes straight into the shell. A panel is drawn over the output, so the shell is never resized by it.
 */
@Composable
internal fun ShellControls(
    state: ShellControlsState,
    shell: ShellTarget,
    preferences: TerminalPreferences,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    val target by rememberUpdatedState(shell)
    val typing = remember(preferences) {
        ShellTyping(
            send = { target.send(it) },
            submitted = { target.submitted?.invoke(it) },
            preferSmallText = { preferences.textSize.write(TerminalTextSize.TINY) },
        )
    }
    LaunchedEffect(shell.isEnabled) { if (!shell.isEnabled) state.typing = false }
    val showsDock = !state.typing && (shell.isEnabled || shell.isBrowsing)
    val bottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding().coerceAtLeast(DOCK_BOTTOM)
    Box(modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            Box(Modifier.weight(1f).fillMaxWidth()) { content() }
            if (state.typing) {
                ShellKeyBar(typing, onDone = { state.typing = false }, Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom)))
            } else if (showsDock) {
                Spacer(Modifier.height(ShellDockHeight + bottom))
            }
        }
        if (showsDock) Dock(state, shell, preferences, typing, Modifier.align(Alignment.BottomCenter).padding(bottom = bottom))
        ShellKeyboard(state.typing, typing, onDismissed = { state.typing = false })
    }
}

private val DOCK_BOTTOM = 22.dp

@Composable
private fun Dock(state: ShellControlsState, shell: ShellTarget, preferences: TerminalPreferences, typing: ShellTyping, modifier: Modifier) {
    var editingCommands by remember { mutableStateOf(false) }
    fun toggle(panel: ShellPanel) {
        state.panel = if (state.panel == panel) null else panel
    }
    val items = buildList {
        add(DockItem(R.string.terminal_dock_keyboard, Icons.Outlined.Keyboard) {
            state.panel = null
            state.typing = true
        })
        add(DockItem(R.string.terminal_dock_keys, Icons.Outlined.KeyboardCommandKey, state.panel == ShellPanel.KEYS) { toggle(ShellPanel.KEYS) })
        shell.toggleFiles?.let { toggleFiles ->
            add(DockItem(R.string.terminal_dock_files, Icons.Outlined.Folder, shell.isBrowsing) {
                state.panel = null
                toggleFiles()
            })
        }
        shell.ports?.let { add(DockItem(R.string.terminal_dock_ports, it.icon, state.panel == ShellPanel.PORTS) { toggle(ShellPanel.PORTS) }) }
        shell.newShell?.let { add(DockItem(R.string.terminal_dock_new, Icons.Outlined.Add, onClick = it)) }
    }
    val panel: (@Composable () -> Unit)? = when (state.panel) {
        ShellPanel.KEYS -> ({ KeysPanel(preferences, typing, shell, close = { state.panel = null }, edit = { editingCommands = true }) })
        ShellPanel.PORTS -> shell.ports?.content
        null -> null
    }
    ShellDock(items, panel, onClosePanel = { state.panel = null }, modifier)
    if (editingCommands) {
        val commands by preferences.quickCommands.all.collectAsState()
        QuickCommandEditor(commands, preferences.quickCommands::save, preferences.quickCommands::delete) { editingCommands = false }
    }
}

@Composable
private fun KeysPanel(preferences: TerminalPreferences, typing: ShellTyping, shell: ShellTarget, close: () -> Unit, edit: () -> Unit) {
    val commands by preferences.quickCommands.all.collectAsState()
    val textSize by preferences.textSize.size.collectAsState()
    TerminalAllKeys(
        AllKeysActions(
            commands = commands,
            textSize = textSize,
            send = typing::press,
            run = {
                close()
                shell.submitted?.invoke(it.command)
                shell.send(it.command + "\r")
            },
            remove = preferences.quickCommands::delete,
            edit = {
                close()
                edit()
            },
            onTextSize = preferences.textSize::write,
        ),
    )
}
