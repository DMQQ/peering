package pl.dmq.peering.feature.remote

import android.content.ClipboardManager
import android.text.format.Formatter
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import kotlinx.coroutines.launch
import pl.dmq.peering.R
import pl.dmq.peering.session.clipboard.ClipboardContent
import pl.dmq.peering.session.clipboard.ClipboardTextLimit
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.wire.MAX_CLIPBOARD_IMAGE_BYTES

/** The phone's side: Show while the text has not been read, Send, and Paste on computer. */
@Composable
internal fun PhoneClipboardRow(
    actions: ClipboardActions,
    manager: ClipboardManager,
    phone: PhoneClip,
    feedback: ClipboardFeedback,
    onShow: () -> Unit,
    onSent: (ClipboardContent) -> Unit,
    confirmed: Boolean,
    onFeedback: (ClipboardFeedback) -> Unit,
    onConfirmed: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    fun report(result: ClipboardFeedback, content: ClipboardContent?) {
        onFeedback(result)
        if (result != ClipboardFeedback.Confirmed) return
        onConfirmed()
        content?.let(onSent)
    }
    fun marked(content: ClipboardContent): ClipboardContent {
        if (!phone.isConcealed) return content
        actions.onConceal(content)
        return content.concealed()
    }
    fun sendImage(paste: Boolean) {
        val uri = manager.imageUri() ?: return
        scope.launch {
            when (val read = ClipboardImages.readPng(context, uri)) {
                is ImageRead.Png -> {
                    val content = marked(ClipboardContent.Image(read.bytes))
                    report(actions.onSendImage(read.bytes, paste).feedback(), content)
                }
                is ImageRead.TooLarge -> report(ClipboardFeedback.TooLarge(read.bytes), null)
                ImageRead.Unreadable -> report(ClipboardFeedback.Silent, null)
            }
        }
    }
    fun sendText(send: (String) -> Unit) {
        val text = (phone as? PhoneClip.Text)?.known ?: manager.readText(context, remembers = !phone.isConcealed) ?: return
        val oversize = ClipboardTextLimit.oversizeBytes(text)
        if (oversize != null) return report(ClipboardFeedback.TextTooLong(oversize), null)
        val content = marked(ClipboardContent.Text(text))
        send(text)
        report(ClipboardFeedback.Confirmed, content)
    }
    val canSend = actions.ready && (phone is PhoneClip.Text || phone is PhoneClip.Image)
    ClipboardRow(
        icon = SessionIcons.phone,
        title = stringResource(R.string.clipboard_phone),
        detail = phoneDetail(phone, feedback),
        empty = phone == PhoneClip.Empty,
        confirmed = confirmed,
    ) {
        if (phone is PhoneClip.Text && phone.known == null) {
            ClipAction(stringResource(R.string.clipboard_show), enabled = true, onClick = onShow)
        }
        ClipAction(stringResource(R.string.clipboard_send), enabled = canSend) {
            if (phone is PhoneClip.Image) sendImage(paste = false) else sendText(actions.onSend)
        }
        ClipAction(stringResource(R.string.clipboard_paste_on_computer), prominent = true, enabled = canSend) {
            if (phone is PhoneClip.Image) sendImage(paste = true) else sendText(actions.onPasteOnComputer)
        }
    }
}

@Composable
private fun phoneDetail(phone: PhoneClip, feedback: ClipboardFeedback): String {
    val context = LocalContext.current
    fun size(bytes: Int) = Formatter.formatShortFileSize(context, bytes.toLong())
    return when {
        feedback is ClipboardFeedback.TooLarge ->
            stringResource(R.string.clipboard_image_too_large, size(feedback.bytes), size(MAX_CLIPBOARD_IMAGE_BYTES))
        feedback is ClipboardFeedback.TextTooLong ->
            stringResource(R.string.clipboard_text_too_long, size(feedback.bytes), size(ClipboardTextLimit.MAXIMUM_ENCODED_BYTES))
        feedback is ClipboardFeedback.Unsupported -> stringResource(R.string.clipboard_image_unsupported)
        phone == PhoneClip.Empty -> stringResource(R.string.clipboard_nothing_copied)
        phone.isConcealed && (phone as? PhoneClip.Text)?.known == null -> stringResource(R.string.clipboard_concealed)
        phone is PhoneClip.Image -> stringResource(R.string.clipboard_image_copied)
        phone is PhoneClip.Text -> phone.known ?: stringResource(R.string.clipboard_foreign_text)
        else -> stringResource(R.string.clipboard_other_copied)
    }
}
