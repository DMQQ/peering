package pl.dmq.peering.feature.share

import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build

/** Reads the documents out of a share intent. The rules are in [SharedFiles]; this only lifts the addresses off the intent. */
internal fun Intent.sharedFiles(ownAuthority: String): List<String> {
    val multiple = streams().map(Uri::toString)
    return SharedFiles.parse(
        action = action,
        single = streams().firstOrNull()?.toString(),
        multiple = multiple,
        clip = clipData?.addresses().orEmpty(),
        ownAuthority = ownAuthority,
    )
}

private fun Intent.streams(): List<Uri> = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
    if (action == Intent.ACTION_SEND_MULTIPLE) {
        getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java).orEmpty()
    } else {
        listOfNotNull(getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java))
    }
} else {
    @Suppress("DEPRECATION")
    if (action == Intent.ACTION_SEND_MULTIPLE) {
        getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
    } else {
        listOfNotNull(getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
    }
}

private fun ClipData.addresses(): List<String> = (0 until itemCount).mapNotNull { getItemAt(it).uri?.toString() }
