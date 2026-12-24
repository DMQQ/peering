package pl.dmq.peering.feature.terminal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.map
import pl.dmq.peering.feature.files.FileBrowsingPort
import pl.dmq.peering.feature.files.FilesRoute
import pl.dmq.peering.feature.files.ShellActions
import pl.dmq.peering.ui.kit.TonalButton
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/**
 * The file browser in place of a terminal. The shell follows the folder on screen, a revealed path lands on its command
 * line, and the keys under it stop a runaway command, since the key bar is away while browsing.
 */
@Composable
internal fun ShellFiles(
    port: FileBrowsingPort,
    isEnabled: Boolean,
    endedMessage: Int,
    send: (String) -> Unit,
    onClose: () -> Unit,
    onReveal: () -> Unit,
) {
    if (!isEnabled) {
        Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
            Text(stringResource(endedMessage), style = PeeringText.subheadline, color = PeeringColors.muted, textAlign = TextAlign.Center)
        }
        return
    }
    val write by rememberUpdatedState(send)
    val reveal by rememberUpdatedState(onReveal)
    val close by rememberUpdatedState(onClose)
    LaunchedEffect(port) {
        port.state.map { it.listing?.path }.filterNotNull().distinctUntilChanged().drop(1)
            .collect { write(ShellPath.changeDirectory(it)) }
    }
    val browsing = remember(port) { ShellBrowsingPort(port, { reveal() }, { close() }) }
    Column(Modifier.fillMaxSize()) {
        Box(Modifier.weight(1f)) { FilesRoute(browsing, onBack = onClose, hosted = true) }
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf(TerminalKeySpecs.interrupt, TerminalKeySpecs.escape, TerminalKeySpecs.tab).forEach { key ->
                TonalButton(onClick = { write(key.bytes) }) { Text(key.title) }
            }
        }
    }
}

/** The browser, leaving for the terminal after it has typed or run something there. */
private class ShellBrowsingPort(
    private val port: FileBrowsingPort,
    private val onPut: () -> Unit,
    private val onRun: () -> Unit,
) : FileBrowsingPort by port {
    override val uploading: StateFlow<Boolean> get() = port.uploading
    override val shell: ShellActions? = port.shell?.let { actions ->
        object : ShellActions by actions {
            override fun putPath(path: String) {
                actions.putPath(path)
                onPut()
            }

            override fun run(path: String) {
                actions.run(path)
                onRun()
            }
        }
    }
}
