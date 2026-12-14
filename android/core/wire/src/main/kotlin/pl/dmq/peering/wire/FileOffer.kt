package pl.dmq.peering.wire

import kotlinx.serialization.Serializable

/**
 * A file or folder someone on the Mac sent to the phone. The phone fetches it by [path] with the downloads it already
 * makes from the Files screen. Sent only to a phone whose hello set [ClientHello.acceptsFileOffers].
 */
@Serializable
data class FileOffer(
    val id: String,
    val name: String,
    /** Absolute, on the Mac. */
    val path: String,
    /** Null for a folder: its size is known only once the Mac has zipped it. */
    val byteCount: Long? = null,
    val isFolder: Boolean,
)
