package pl.dmq.peering.feature.terminal

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import pl.dmq.peering.ui.theme.CompactKeyShape
import pl.dmq.peering.ui.theme.KeyboardBarShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.OpenWith
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.dictation.DictationNotice
import pl.dmq.peering.feature.remote.dictation.DictationOverlay
import pl.dmq.peering.feature.remote.dictation.VoiceDictation
import pl.dmq.peering.feature.remote.dictation.rememberVoiceDictation
import pl.dmq.peering.session.terminal.ShellTyping
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors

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
    Row(verticalAlignment = Alignment.CenterVertically) {
        Row(
            Modifier.weight(1f).horizontalScroll(rememberScrollState()).padding(horizontal = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            DoneKey(onDone)
            Key(stringResource(R.string.dictation_start), onDictate, icon = SessionIcons.microphone)
            Box(Modifier.width(1.dp).height(24.dp).background(Color.White.copy(alpha = 0.2f)))
            SpecKey(TerminalKeySpecs.escape, typing)
            SpecKey(TerminalKeySpecs.tab, typing)
            // Before ^C: the last key of the row is half hidden on most phones until the row is scrolled.
            ArrowsKey(typing)
            SpecKey(TerminalKeySpecs.interrupt, typing)
        }
        Box(Modifier.padding(end = 10.dp)) { Key(stringResource(R.string.terminal_key_return), typing::enter, icon = SessionIcons.enter) }
    }
}

@Composable
private fun SpecKey(key: TerminalKeySpec, typing: ShellTyping) = Key(stringResource(key.label), { typing.press(key.bytes) }, face = key.title)

@Composable
private fun ArrowsKey(typing: ShellTyping) {
    var isOpen by remember { mutableStateOf(false) }
    Box {
        Key(stringResource(R.string.terminal_key_arrows), { isOpen = !isOpen }, icon = Icons.Outlined.OpenWith, isOn = isOpen)
        ArrowPad(isOpen, onClose = { isOpen = false }) { typing.press(it.bytes) }
    }
}

@Composable
private fun DoneKey(onDone: () -> Unit) {
    val label = stringResource(R.string.terminal_hide_keyboard)
    Row(
        Modifier.height(40.dp).clip(CircleShape).background(PeeringColors.accent).tappable(onDone)
            .semantics { contentDescription = label }.padding(horizontal = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(SessionIcons.hideKeyboard, null, tint = Color.White, modifier = Modifier.size(18.dp))
        Text(stringResource(R.string.terminal_key_done), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun Key(name: String, onClick: () -> Unit, icon: ImageVector? = null, face: String? = null, isOn: Boolean? = null) {
    Box(
        Modifier.heightIn(min = 40.dp).widthIn(min = 40.dp).clip(CompactKeyShape)
            .background(PeeringColors.ink.copy(alpha = if (isOn == true) 0.24f else 0.1f)).tappable(onClick)
            .semantics {
                contentDescription = name
                isOn?.let { selected = it }
            }
            .padding(horizontal = 12.dp),
        contentAlignment = Alignment.Center,
    ) {
        if (icon != null) Icon(icon, null, tint = PeeringColors.ink, modifier = Modifier.size(20.dp))
        if (face != null) Text(face, color = PeeringColors.ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
    }
}
