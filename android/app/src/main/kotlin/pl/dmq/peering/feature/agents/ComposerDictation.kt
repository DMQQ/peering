package pl.dmq.peering.feature.agents

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import pl.dmq.peering.feature.remote.dictation.DictationNotice
import pl.dmq.peering.feature.remote.dictation.VoiceDictation

/** Speech heard into the prompt goes after what was already typed, never in place of it. */
object DictatedText {
    fun joined(typed: String, heard: String): String {
        val words = heard.trim()
        if (words.isEmpty()) return typed
        if (typed.isEmpty() || typed.last().isWhitespace()) return typed + words
        return "$typed $words"
    }
}

/** Why the microphone could not listen: permission refused, with a way to Settings, or no recogniser on the phone. */
@Composable
internal fun DictationMessage(dictation: VoiceDictation) {
    val denied = dictation.state == VoiceDictation.State.Denied
    if (!denied && dictation.state != VoiceDictation.State.Unavailable) return
    DictationNotice(denied = denied, dismiss = dictation::dismissMessage, modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp))
}
