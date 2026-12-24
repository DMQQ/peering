package pl.dmq.peering.ui.wiring

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.core.content.FileProvider
import java.io.File
import pl.dmq.peering.R

/** Opens a draft email to [address] in the phone's mail app. Without one, the user is told rather than left with nothing happening. */
internal fun Context.composeEmail(address: String, subject: String, body: String, attachment: File? = null) {
    val mail = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:"))
    // Only a send can carry a file; the selector keeps it to mail apps.
    val intent = if (attachment == null) mail else sharing(Intent(Intent.ACTION_SEND).apply { selector = mail }, attachment)
    intent.apply {
        putExtra(Intent.EXTRA_EMAIL, arrayOf(address))
        putExtra(Intent.EXTRA_SUBJECT, subject)
        putExtra(Intent.EXTRA_TEXT, body)
    }
    try {
        startActivity(intent)
    } catch (failure: ActivityNotFoundException) {
        Toast.makeText(this, R.string.settings_no_mail_app, Toast.LENGTH_LONG).show()
    }
}

/** Offers a text file from the shared cache folder to whichever app the user picks. */
internal fun Context.shareFile(file: File) {
    startActivity(Intent.createChooser(sharing(Intent(Intent.ACTION_SEND), file), null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}

private fun Context.sharing(intent: Intent, file: File): Intent = intent.apply {
    val uri = FileProvider.getUriForFile(this@sharing, "$packageName.shared", file)
    type = "text/plain"
    putExtra(Intent.EXTRA_STREAM, uri)
    clipData = ClipData.newRawUri(file.name, uri)
    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
}

/** Offers [text] to whichever app the user picks to send it with. */
internal fun Context.shareText(text: String) {
    val send = Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(Intent.EXTRA_TEXT, text)
    }
    startActivity(Intent.createChooser(send, null))
}

/** Opens [url] in the browser the phone has chosen. Without one, the user is told rather than left with nothing happening. */
internal fun Context.openWebPage(url: String) {
    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
    try {
        startActivity(intent)
    } catch (failure: ActivityNotFoundException) {
        Toast.makeText(this, R.string.legal_no_browser, Toast.LENGTH_LONG).show()
    }
}
