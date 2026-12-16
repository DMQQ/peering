package pl.dmq.peering.session.agent

import java.text.Normalizer

/** Which folder a listing from the Mac belongs to. */
object AgentFolderPath {
    private val aliasedRoots = listOf("/private/tmp", "/private/var", "/private/etc")

    /** The `/Users/<name>` folder a path lies in, or null for a path outside any user's folder. */
    fun userHome(containing: String?): String? {
        val parts = containing?.split('/')?.filter { it.isNotEmpty() } ?: return null
        if (parts.size < 2 || parts[0] != "Users") return null
        return "/Users/" + parts[1]
    }

    /**
     * Whether a listing of [listed] answers a page that asked for [requested] (null asks for home). Replies carry no
     * request id and a slow folder (Desktop waits on a privacy check) can answer after the next page has asked.
     */
    fun listing(listed: String?, requested: String?, home: String?): Boolean {
        if (listed == null) return false
        if (requested != null) return sameFolder(listed, requested)
        if (home != null) return sameFolder(listed, home)
        return listed == userHome(listed)
    }

    /**
     * The Mac answers with the path it standardised: no trailing slash, no `/private` in front of `/tmp`, `/var` or `/etc`,
     * and names in its own Unicode form. Comparing the raw strings left a page waiting for ever for a reply it had received.
     */
    private fun sameFolder(listed: String, requested: String): Boolean = canonical(listed) == canonical(requested)

    private fun canonical(path: String): String {
        var result = Normalizer.normalize(path, Normalizer.Form.NFC)
        while (result.length > 1 && result.endsWith("/")) result = result.dropLast(1)
        if (aliasedRoots.any { result == it || result.startsWith("$it/") }) result = result.removePrefix("/private")
        return result
    }
}
