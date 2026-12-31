package pl.dmq.peering.session.files

import pl.dmq.peering.wire.RemoteFileOperation

/**
 * A rename or a delete can take [folder] with it. Returns the folder's new name, or the nearest folder left standing, or
 * null when the change leaves it where it is.
 */
internal fun RemoteFileOperation.folderAfter(folder: String): String? = when (this) {
    is RemoteFileOperation.Create -> null
    is RemoteFileOperation.Rename -> pathBelow(folder, path)?.let { below ->
        FilePath.parent(path)?.let { parent -> below.fold(FilePath.child(parent, to), FilePath::child) }
    }
    is RemoteFileOperation.Delete -> pathBelow(folder, path)?.let { FilePath.parent(path) }
}

/** The steps from [ancestor] down to [folder], empty when they are the same, or null when [folder] is not in it. */
private fun pathBelow(folder: String, ancestor: String): List<String>? = when {
    folder == ancestor -> emptyList()
    folder.startsWith("$ancestor/") -> folder.removePrefix("$ancestor/").split('/')
    else -> null
}
