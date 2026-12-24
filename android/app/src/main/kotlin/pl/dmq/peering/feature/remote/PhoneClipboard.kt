package pl.dmq.peering.feature.remote

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.net.Uri
import pl.dmq.peering.session.clipboard.ClipboardContent
import pl.dmq.peering.session.clipboard.KnownPhoneText

/** What the phone's clipboard holds, told from its description alone, so that nothing is read until asked. */
sealed interface PhoneClip {
    data object Empty : PhoneClip

    /** [known] is null until this app has read or written this clip; [stamp] tells clips apart. */
    data class Text(val stamp: Long, val known: String?) : PhoneClip

    data class Image(val stamp: Long) : PhoneClip

    data object Other : PhoneClip
}

private val knownPhoneText = KnownPhoneText()

internal fun ClipboardManager.describeClip(): PhoneClip {
    val description = primaryClipDescription ?: return PhoneClip.Empty
    return when {
        description.hasMimeType("image/*") -> PhoneClip.Image(description.timestamp)
        description.hasMimeType("text/*") -> PhoneClip.Text(description.timestamp, knownPhoneText.textFor(description.timestamp))
        else -> PhoneClip.Other
    }
}

/** Reads the clip, which shows the system's notice, so only on a tap. Null when it holds no text. */
internal fun ClipboardManager.readText(context: Context): String? {
    val text = primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(context)?.toString()
    if (text.isNullOrEmpty()) return null
    rememberText(text)
    return text
}

/** The picture a clipboard URI names; its bytes are read only when the user sends it. */
internal fun ClipboardManager.imageUri(): Uri? = primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri

internal fun ClipboardManager.copyText(label: String, text: String) {
    setPrimaryClip(ClipData.newPlainText(label, text))
    rememberText(text)
}

private fun ClipboardManager.rememberText(text: String) {
    primaryClipDescription?.let { knownPhoneText.remember(it.timestamp, text) }
}

internal fun ClipboardManager.copyImage(context: Context, label: String, uri: Uri) {
    setPrimaryClip(ClipData.newUri(context.contentResolver, label, uri))
}

/** Puts [content] on the phone clipboard; a picture goes through a content URI of the app shared cache. */
internal suspend fun ClipboardManager.copyContent(context: Context, label: String, content: ClipboardContent?) {
    when (content) {
        is ClipboardContent.Text -> copyText(label, content.text)
        is ClipboardContent.Image -> copyImage(context, label, ClipboardImages.share(context, content.png))
        null -> Unit
    }
}
