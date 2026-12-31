package pl.dmq.peering.feature.terminal

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.ArrowsStripKey
import pl.dmq.peering.feature.remote.KeyStripRow
import pl.dmq.peering.feature.remote.KeyStripRule
import pl.dmq.peering.feature.remote.StripKey
import pl.dmq.peering.feature.remote.dictation.DictationNotice
import pl.dmq.peering.feature.remote.dictation.DictationOverlay
import pl.dmq.peering.feature.remote.dictation.VoiceDictation
import pl.dmq.peering.feature.remote.dictation.rememberVoiceDictation
import pl.dmq.peering.session.terminal.ShellTyping
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.KeyboardBarShape

/** The strip over the soft keyboard: the keys a phone keyboard lacks, with Return pinned at the end. */
@Composable
internal fun ShellKeyBar(typing: ShellTyping, onDone: () -> Unit, modifier: Modifier = Modifier) {
    val dictation = rememberVoiceDictation()
    DisposableEffect(dictation) { onDispose(dictation::cancel) }
    Box(modifier.padding(8.dp).fillMaxWidth().sessionSurface(KeyboardBarShape).padding(vertical = 10.dp)) {
        when (dictation.state) {
            VoiceDictation.State.Listening, VoiceDictation.State.Finishing -> DictationOverlay(dictation, Modifier.padding(horizontal = 10.dp))
            VoiceDictation.State.Denied, VoiceDictation.State.Unavailable -> DictationNotice(
                denied = dictation.state == VoiceDictation.State.Denied,
                dismiss = dictation::dismissMessage,
                modifier = Modifier.padding(horizontal = 10.dp),
            )
            VoiceDictation.State.Idle -> Keys(typing, onDone) { dictation.start(typing::type) }
        }
    }
}

@Composable
private fun Keys(typing: ShellTyping, onDone: () -> Unit, onDictate: () -> Unit) {
    KeyStripRow(onDone, typing::enter) {
        StripKey(stringResource(R.string.dictation_start), onDictate, icon = SessionIcons.microphone)
        KeyStripRule()
        StripKey(stringResource(R.string.remote_key_escape_short), { typing.press(TerminalKeySpecs.escape.bytes) }, icon = SessionIcons.escape, name = stringResource(R.string.terminal_key_escape))
        // Before Tab: a phone shows two whole keys after the rule until the row is scrolled.
        ArrowsStripKey { typing.press(TerminalKeySpecs.bytes(it)) }
        StripKey(stringResource(R.string.terminal_key_tab), { typing.press(TerminalKeySpecs.tab.bytes) }, icon = SessionIcons.tab)
        StripKey("Ctrl C", { typing.press(TerminalKeySpecs.interrupt.bytes) }, name = stringResource(R.string.terminal_key_interrupt))
    }
}
