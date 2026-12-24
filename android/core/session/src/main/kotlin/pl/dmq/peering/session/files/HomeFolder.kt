package pl.dmq.peering.session.files

/** Where a browser for people who are not developers stops climbing, and what it calls the folders on the way. */
object HomeFolder {
    private const val TRAIL_LENGTH = 3

    /** The `/Users/<name>` folder a path lies in, or null outside any user's folder. */
    fun userHome(path: String?): String? {
        val parts = path?.split('/')?.filter { it.isNotEmpty() } ?: return null
        return if (parts.size >= 2 && parts[0] == "Users") "/Users/" + parts[1] else null
    }

    /** The folder above [path] that may be offered: none at a root or at [floor]. */
    fun parent(path: String?, floor: String?): String? =
        if (path == null || path == floor) null else FilePath.parent(path)

    /** The home folder by what it is rather than by the account's short name. */
    fun title(path: String, floor: String?, homeWord: String): String =
        if (path == floor) homeWord else FilePath.name(path)

    /** The folders above [path] that may be offered, nearest first, down to [floor]. */
    fun ancestors(path: String?, floor: String?): List<String> =
        generateSequence(parent(path, floor)) { parent(it, floor) }.toList()

    /** Up to three folders above [path], the nearest last, so a deep page says where it is. The root is not named. */
    fun trail(path: String?, floor: String?, homeWord: String): String? {
        val names = ancestors(path, floor).filterNot(FilePath::isRoot).take(TRAIL_LENGTH).reversed()
        return names.joinToString(" › ") { title(it, floor, homeWord) }.ifEmpty { null }
    }
}
