package pl.dmq.peering.session.files

/**
 * What the file browser shows. [browseFailure] and [listing] are not both set: a failed listing clears the folder
 * on screen, and a listing that arrives clears the failure.
 */
data class FileBrowserState(
    val listing: DirectoryModel? = null,
    val listingLoading: Boolean = false,
    val browseFailure: String? = null,
    /** The folder last asked for, or null for the home folder. */
    val askedPath: String? = null,
    val foldersRead: Set<String> = emptySet(),
    val preview: FilePreview? = null,
    val transfer: FileTransfer = FileTransfer.Idle,
    val changes: FileChanges = FileChanges(),
    val upload: FileUpload = FileUpload.Idle,
    val folderUpload: FolderUploadProgress? = null,
    val save: FileSave? = null,
    /** The last search asked for, or null before one. */
    val search: FileSearch? = null,
) {
    val isListingUnanswered: Boolean get() = browseFailure == UNANSWERED

    internal companion object {
        const val UNANSWERED = "The computer did not answer in time."
    }
}
