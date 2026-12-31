package pl.dmq.peering.feature.remote

import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import pl.dmq.peering.R
import pl.dmq.peering.session.clipboard.ClipboardContent
import pl.dmq.peering.session.clipboard.ClipboardEntry
import pl.dmq.peering.session.clipboard.ClipboardPush
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.rowSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** What the Clipboard panel asks of the session. */
class ClipboardActions(
    val ready: Boolean,
    val host: ClipboardContent?,
    val history: List<ClipboardEntry>,
    val onRequestHost: () -> Unit,
    val onSend: (String) -> Unit,
    val onPasteOnComputer: (String) -> Unit,
    val onConceal: (ClipboardContent) -> Unit,
    val onSendImage: (png: ByteArray, paste: Boolean) -> ClipboardPush,
    val onRemoveEntry: (Long) -> Unit,
    val onClearHistory: () -> Unit,
)

private enum class Side { PHONE, COMPUTER }

/**
 * The Clipboard panel: the phone's row, with Send and Paste on computer, the computer's row, with Copy to phone, and
 * the History row that opens the list of what moved. Text and pictures move only when asked: the computer's clipboard
 * is read when the panel opens and again on request.
 */
@Composable
fun ClipboardPanel(actions: ClipboardActions, modifier: Modifier = Modifier) {
    var showingHistory by remember { mutableStateOf(false) }
    // What was last sent is what the computer holds now, until it answers again.
    var sent by remember { mutableStateOf<ClipboardContent?>(null) }
    LaunchedEffect(actions.host) { sent = null }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { actions.onRequestHost() }
    if (showingHistory) {
        ClipboardHistoryList(actions, onSent = { sent = it }, onBack = { showingHistory = false }, modifier)
    } else {
        ClipboardOverview(actions, sent ?: actions.host, onSent = { sent = it }, onHistory = { showingHistory = true }, modifier)
    }
}

@Composable
private fun ClipboardOverview(
    actions: ClipboardActions,
    host: ClipboardContent?,
    onSent: (ClipboardContent) -> Unit,
    onHistory: () -> Unit,
    modifier: Modifier,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val manager = remember(context) { context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager }
    var phone by remember { mutableStateOf(manager.describeClip()) }
    var confirmed by remember { mutableStateOf<Side?>(null) }
    var feedback by remember { mutableStateOf<ClipboardFeedback>(ClipboardFeedback.Silent) }
    OnPrimaryClipChanged(manager) {
        phone = manager.describeClip()
        feedback = ClipboardFeedback.Silent
    }
    // The clipboard is readable only with window focus, and may have changed while the app was away.
    val focused = LocalWindowInfo.current.isWindowFocused
    LaunchedEffect(focused) { if (focused) phone = manager.describeClip() }
    LaunchedEffect(confirmed) {
        if (confirmed != null) {
            delay(CONFIRM_MILLIS)
            confirmed = null
        }
    }
    Column(modifier.fillMaxWidth().padding(10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        PhoneClipboardRow(
            actions, manager, phone, feedback,
            onShow = {
                manager.readText(context)
                phone = manager.describeClip()
            },
            onSent = onSent,
            confirmed = confirmed == Side.PHONE,
            onFeedback = { feedback = it },
            onConfirmed = { confirmed = Side.PHONE },
        )
        ComputerClipboardRow(
            host,
            checking = host == null && actions.ready,
            confirmed = confirmed == Side.COMPUTER,
            onCopy = {
                scope.launch {
                    manager.copyContent(context, context.getString(R.string.clipboard_computer), host)
                    confirmed = Side.COMPUTER
                }
            },
        )
        if (actions.history.isNotEmpty()) HistoryRow(actions.history.size, onHistory)
    }
}

@Composable
private fun OnPrimaryClipChanged(manager: ClipboardManager, onChanged: () -> Unit) {
    DisposableEffect(manager) {
        val listener = ClipboardManager.OnPrimaryClipChangedListener { onChanged() }
        manager.addPrimaryClipChangedListener(listener)
        onDispose { manager.removePrimaryClipChangedListener(listener) }
    }
}

@Composable
private fun ComputerClipboardRow(host: ClipboardContent?, checking: Boolean, confirmed: Boolean, onCopy: () -> Unit) {
    val hasHostContent = host is ClipboardContent.Image || (host is ClipboardContent.Text && host.text.isNotEmpty())
    ClipboardRow(
        icon = AppIcons.computer,
        title = stringResource(R.string.clipboard_computer),
        detail = when {
            checking -> stringResource(R.string.clipboard_checking)
            host == null -> stringResource(R.string.clipboard_not_checked)
            hasHostContent && host.isConcealed -> stringResource(R.string.clipboard_concealed)
            host is ClipboardContent.Image -> stringResource(R.string.clipboard_image)
            host is ClipboardContent.Text && hasHostContent -> host.text
            else -> stringResource(R.string.clipboard_nothing_to_copy)
        },
        empty = !hasHostContent,
        confirmed = confirmed,
    ) {
        ClipAction(stringResource(R.string.clipboard_copy_to_phone), enabled = hasHostContent, onClick = onCopy)
    }
}

@Composable
private fun HistoryRow(count: Int, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().rowSurface().tappable(onClick).padding(10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(11.dp),
    ) {
        ClipboardIconTile(SessionIcons.history)
        Text(stringResource(R.string.clipboard_history), style = PeeringText.subheadlineMedium, color = PeeringColors.ink)
        Text(count.toString(), style = PeeringText.caption, color = PeeringColors.muted)
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.End) {
            Icon(AppIcons.chevronRight, contentDescription = null, tint = PeeringColors.tertiary, modifier = Modifier.size(18.dp))
        }
    }
}

private const val CONFIRM_MILLIS = 1_500L
