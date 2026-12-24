package pl.dmq.peering.feature.terminal

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import kotlinx.coroutines.launch
import pl.dmq.peering.R
import pl.dmq.peering.feature.files.FileBrowsingPort
import pl.dmq.peering.session.terminal.TerminalSessions
import pl.dmq.peering.session.terminal.TerminalTab
import pl.dmq.peering.ui.theme.PeeringColors

/** What the screen keeps beyond the shells themselves: saved commands and the log's type size. */
class TerminalPreferences(val quickCommands: QuickCommands, val textSize: TerminalTextSizeSetting, val agentHistory: AgentLaunchHistory)

/**
 * One of a Mac's shells as its own screen, laid out as the iPhone does: the strip of shells in the header, the output,
 * and the dock or the key bar under it. [connected] is true while the session is live. [onEnded] runs after the shell
 * on screen is ended. With [files] the dock can browse the Mac in place of the terminal.
 */
@Composable
fun TerminalRoute(
    sessions: TerminalSessions,
    preferences: TerminalPreferences,
    connected: Boolean,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    onEnded: (() -> Unit)? = null,
    files: FileBrowsingPort? = null,
) {
    val state by sessions.state.collectAsState()
    val selected = state.selected
    val snackbar = remember { SnackbarHostState() }
    val controls = remember { ShellControlsState() }
    var browsing by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf<TerminalTab?>(null) }
    var pendingEnd by remember { mutableStateOf<TerminalTab?>(null) }

    LaunchedEffect(state.failure) {
        state.failure?.let {
            snackbar.showSnackbar(it)
            sessions.dismissFailure()
        }
    }
    fun endNow(tab: TerminalTab) {
        sessions.close(tab.id)
        onEnded?.invoke()
    }
    fun requestEnd(tab: TerminalTab) {
        if (tab.isRunning || sessions.frames(tab.id).value.hasPrinted()) pendingEnd = tab else endNow(tab)
    }
    val actions = tabActions(sessions, snackbar, ::requestEnd) { renaming = it }

    Box(modifier.fillMaxSize().background(PeeringColors.backdrop)) {
        Column(Modifier.fillMaxSize()) {
            TerminalHeader(onBack, onEnd = selected?.let { tab -> { requestEnd(tab) } }) {
                if (state.tabs.isNotEmpty()) {
                    TerminalTabs(state.tabs, state.selectedID, { rememberHasPrinted(sessions, it.id).value }, actions)
                }
            }
            when {
                !state.loaded -> TerminalLoading(waitingForConnection = !connected)
                selected == null -> TerminalEnded()
                else -> key(selected.id) {
                    MacShell(sessions, selected, preferences, controls, files, browsing) { browsing = it }
                }
            }
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter))
    }
    BackHandler(enabled = controls.panel != null) { controls.panel = null }
    renaming?.let { tab ->
        RenameTerminalDialog(tab, onCancel = { renaming = null }, onSave = {
            sessions.rename(tab.id, it)
            renaming = null
        })
    }
    pendingEnd?.let { tab ->
        EndTerminalPrompt(tab, onKeep = { pendingEnd = null }, onEnd = {
            endNow(tab)
            pendingEnd = null
        })
    }
}

@Composable
private fun tabActions(
    sessions: TerminalSessions,
    snackbar: SnackbarHostState,
    onClose: (TerminalTab) -> Unit,
    onRename: (TerminalTab) -> Unit,
): TerminalTabActions {
    val scope = rememberCoroutineScope()
    val clipboard = LocalClipboardManager.current
    val copied = stringResource(R.string.terminal_copied)
    return TerminalTabActions(
        onSelect = { sessions.select(it.id) },
        onClose = onClose,
        onRename = onRename,
        onCopy = { tab ->
            clipboard.setText(AnnotatedString(screenText(sessions, tab)))
            scope.launch { snackbar.showSnackbar(copied) }
        },
    )
}

@Composable
private fun MacShell(
    sessions: TerminalSessions,
    tab: TerminalTab,
    preferences: TerminalPreferences,
    controls: ShellControlsState,
    files: FileBrowsingPort?,
    browsing: Boolean,
    setBrowsing: (Boolean) -> Unit,
) {
    val target = ShellTarget(
        isEnabled = tab.isRunning,
        isBrowsing = browsing,
        send = { sessions.input(tab.id, it) },
        submitted = { sessions.submitted(tab.id, it) },
        toggleFiles = files?.let { { controls.typing = false; setBrowsing(!browsing) } },
    )
    ShellControls(controls, target, preferences) {
        if (browsing && files != null) {
            ShellFiles(
                files,
                isEnabled = tab.isRunning,
                endedMessage = R.string.terminal_browse_ended,
                send = target.send,
                onClose = { setBrowsing(false) },
                onReveal = {
                    setBrowsing(false)
                    controls.typing = true
                },
            )
        } else {
            TerminalOutput(sessions, tab, preferences, controls, stringResource(R.string.terminal_starting))
        }
    }
}

private fun screenText(sessions: TerminalSessions, tab: TerminalTab): String {
    val snapshot = sessions.snapshot(tab.id)
    return snapshot.lines.takeLast(snapshot.rows).joinToString("\n") { it.text.trimEnd() }.trimEnd()
}
