package pl.dmq.peering.feature.agents

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.MutableStateFlow
import pl.dmq.peering.feature.agents.attach.AttachmentTray
import pl.dmq.peering.feature.agents.guard.GuardBanner
import pl.dmq.peering.feature.remote.dictation.rememberVoiceDictation
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.FollowUp
import pl.dmq.peering.ui.theme.NoticeCardShape
import pl.dmq.peering.ui.theme.PeeringColors

/** What the tray asks the chat screen to do. */
internal class TrayActions(
    val followUp: (FollowUp) -> Unit,
    val usage: () -> Unit,
    val continueChat: () -> Unit,
    val newChat: () -> Unit,
    /** Null unless the last turn can be watched on the computer. */
    val watchOnMac: (() -> Unit)? = null,
)

/**
 * Everything under the conversation, on one surface: warnings, files, a quote, then either the text box with its
 * hints or chips, or the way to go on with a chat that cannot take a message.
 */
@Composable
internal fun ChatTray(
    port: AgentsPort,
    session: AgentChatSession?,
    ui: ChatUi,
    composer: ComposerPresenter,
    hints: ComposerHints?,
    followUps: List<FollowUp>,
    focus: FocusRequester,
    actions: TrayActions,
) {
    val input by composer.ui.collectAsState()
    val hint by (hints?.hint ?: remember { MutableStateFlow<ComposerHint>(ComposerHint.None) }).collectAsState()
    val dictation = rememberVoiceDictation()
    Column(
        Modifier
            .navigationBarsPadding()
            .imePadding()
            .padding(start = 12.dp, end = 12.dp, bottom = 8.dp)
            .fillMaxWidth()
            .clip(NoticeCardShape)
            .background(PeeringColors.containerHigh)
            .animateContentSize()
            .padding(8.dp),
    ) {
        session?.let { GuardBanner(port, it) }
        DictationMessage(dictation)
        AttachmentTray(input.attachments, input.uploadingName, onRemoveAttached = composer::detach, onRemoveFailed = composer::removeFailedAttachment)
        Quote(input.quote, composer::removeQuote)
        when (ui.bottom) {
            ChatBottom.PAUSED -> PausedBar(actions.continueChat)
            ChatBottom.EXPIRED -> ExpiredBar(actions.newChat)
            ChatBottom.COMPOSER -> {
                if (hint != ComposerHint.None) {
                    ComposerHintPanel(hint, onSlash = composer::pickSlash, onMention = composer::pickMention)
                } else {
                    ChipRow(if (input.text.isEmpty()) followUps else emptyList(), ui.chip, actions.followUp, actions.usage, actions.watchOnMac)
                }
                ComposerRow(composer, input, dictation, focus)
            }
        }
    }
}

@Composable
private fun Quote(quote: String?, onRemove: () -> Unit) {
    // Kept so the card still has its words while it leaves.
    var shown by remember { mutableStateOf("") }
    if (quote != null) shown = quote
    AnimatedVisibility(quote != null) {
        QuoteCard(shown, Modifier.fillMaxWidth().padding(start = 8.dp, end = 8.dp, bottom = 8.dp), onRemove)
    }
}
