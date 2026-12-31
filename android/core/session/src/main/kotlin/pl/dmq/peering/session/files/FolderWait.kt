package pl.dmq.peering.session.files

/**
 * What a folder that is slow to answer is probably waiting for. The phone cannot see the Mac's permission question, so
 * it is only mentioned for a folder macOS asks about and that has not been read yet.
 */
enum class FolderWait {
    MAY_NEED_PERMISSION,
    SLOW,
    ;

    companion object {
        private val PROTECTED_FOLDERS = setOf("Desktop", "Documents", "Downloads")

        /** [alreadyRead] are the folders listed so far. macOS asks once for all of Desktop, so one listing under it answers for the rest. */
        fun of(path: String?, alreadyRead: Set<String>): FolderWait {
            val asked = permissionRoot(path) ?: return SLOW
            return if (alreadyRead.any { permissionRoot(it) == asked }) SLOW else MAY_NEED_PERMISSION
        }

        /** The folder macOS asks about on behalf of everything in it, or null where it asks nothing. */
        private fun permissionRoot(path: String?): String? {
            val parts = path?.split('/')?.filter { it.isNotEmpty() } ?: return null
            if (parts.size >= 2 && parts[0] == "Volumes") return "/Volumes/${parts[1]}"
            val home = HomeFolder.userHome(path) ?: return null
            return parts.getOrNull(2)?.takeIf { it in PROTECTED_FOLDERS }?.let { "$home/$it" }
        }
    }
}
