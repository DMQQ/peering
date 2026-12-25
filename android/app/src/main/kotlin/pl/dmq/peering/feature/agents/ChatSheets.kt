package pl.dmq.peering.feature.agents

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.guard.SpendingCapSheet
import pl.dmq.peering.session.agent.TranscriptRow
import pl.dmq.peering.session.agent.pendingApprovals
import pl.dmq.peering.ui.kit.PeeringAlert

/** Which sheet or dialog the chat has open over it. */
internal enum class ChatOverlay { USAGE, SPENDING_CAP, CHANGES, PREVIEW, RENAME, MODEL, END, SWITCHER }

@Composable
internal fun ChatSheets(
    overlay: ChatOverlay?,
    ui: ChatUi,
    chat: ChatPresenter,
    composer: ComposerPresenter,
    port: AgentsPort,
    tabOrder: ChatTabOrder,
    show: (ChatOverlay?) -> Unit,
    onEnded: () -> Unit,
) {
    val dismiss = { show(null) }
    val input by composer.ui.collectAsState()
    when (overlay) {
        ChatOverlay.USAGE -> UsageSheet(usage = ui.usage, agentName = ui.agentName, onDismiss = dismiss)
        ChatOverlay.SPENDING_CAP -> ui.sessionID?.let { SpendingCapSheet(port, it, dismiss) }
        ChatOverlay.MODEL -> CustomModelDialog(input.model.orEmpty(), onUse = { composer.setModel(it) }, onDismiss = dismiss)
        ChatOverlay.RENAME -> RenameDialog(
            initial = ui.title,
            onSave = {
                chat.rename(it)
                dismiss()
            },
            onDismiss = dismiss,
        )
        ChatOverlay.END -> PeeringAlert(
            title = stringResource(R.string.agents_close_title, ui.title),
            message = stringResource(R.string.agents_close_message),
            confirm = stringResource(R.string.agents_end),
            onConfirm = {
                dismiss()
                onEnded()
            },
            cancel = stringResource(R.string.agents_end_keep),
            onCancel = dismiss,
            destructive = true,
        )
        ChatOverlay.SWITCHER -> Switcher(port, tabOrder, show)
        ChatOverlay.CHANGES, ChatOverlay.PREVIEW, null -> Unit
    }
}

@Composable
private fun Switcher(port: AgentsPort, tabOrder: ChatTabOrder, show: (ChatOverlay?) -> Unit) {
    val chats by port.chats.collectAsState()
    val order by tabOrder.order.collectAsState()
    val cards = remember(chats, order) { SwitcherCard.of(chats, order) }
    // The sheet's own menu acts on the chat it was opened for, which has to be the selected one first.
    fun open(id: String, then: ChatOverlay?) {
        port.select(id)
        show(then)
    }
    ChatSwitcherSheet(
        cards = cards,
        onOpen = { open(it, null) },
        onRename = { open(it, ChatOverlay.RENAME) },
        onClose = { open(it, ChatOverlay.END) },
        onReordered = tabOrder::remember,
        onDismiss = { show(null) },
    )
}

/** The approval sheet opens by itself when the agent asks, and again from a tool card's Review. */
@Composable
internal fun ChatApprovals(port: AgentsPort, sessionID: String?, rows: List<TranscriptRow>, reviewing: String?, onDismiss: () -> Unit) {
    val pending = remember(rows) { pendingApprovals(rows) }
    val approval = pending.firstOrNull { it.approvalID == reviewing } ?: return
    sessionID?.let { ApprovalSheet(port, it, approval, onDismiss = onDismiss) }
}
