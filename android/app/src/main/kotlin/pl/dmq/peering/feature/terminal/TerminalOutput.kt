package pl.dmq.peering.feature.terminal

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import pl.dmq.peering.session.terminal.TerminalSessions
import pl.dmq.peering.session.terminal.TerminalTab
import pl.dmq.peering.ui.theme.PeeringColors

/** One shell's output, or what stands in for it until the first byte arrives. A tap raises the keyboard. */
@Composable
internal fun TerminalOutput(
    sessions: TerminalSessions,
    tab: TerminalTab,
    preferences: TerminalPreferences,
    controls: ShellControlsState,
    startingTitle: String,
) {
    val printed by rememberHasPrinted(sessions, tab.id)
    val textSize by preferences.textSize.size.collectAsState()
    Box(Modifier.fillMaxSize()) {
        TerminalCanvas(
            frames = sessions.frames(tab.id),
            onGrid = { columns, rows -> sessions.resize(tab.id, columns, rows) },
            onTap = { if (tab.isRunning) controls.typing = true },
            onPullDown = { controls.typing = false },
            typing = controls.typing,
            showsCursor = tab.isRunning && printed,
            fontSize = textSize.points,
            modifier = Modifier.fillMaxSize(),
        )
        AnimatedContent(!printed, transitionSpec = { fadeIn() togetherWith fadeOut() }, label = "terminalStarting") { waiting ->
            if (waiting) {
                Box(Modifier.fillMaxSize().background(PeeringColors.backdrop)) {
                    if (tab.isRunning) TerminalStarting(startingTitle) else TerminalNothingPrinted()
                }
            }
        }
    }
}
