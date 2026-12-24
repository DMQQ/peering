package pl.dmq.peering.session.files

/**
 * Edited text on its way back to the file it came from. Kept apart from [FileUpload], which is what the transfer toast
 * shows; [failure] is why the last attempt did not save.
 */
data class FileSave(
    val path: String,
    val bytes: ByteArray,
    val isSaving: Boolean = true,
    val failure: String? = null,
)
