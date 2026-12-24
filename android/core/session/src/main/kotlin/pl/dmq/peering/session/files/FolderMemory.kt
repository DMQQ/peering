package pl.dmq.peering.session.files

import pl.dmq.peering.session.ports.KeyValueStore

/** The folder the files browser was last in, kept per computer so a reconnect lands there. */
class FolderMemory(private val store: KeyValueStore) {
    fun folder(computer: String): String? = store.read(key(computer))?.takeIf { it.startsWith('/') }

    fun remember(path: String, computer: String) {
        if (path.startsWith('/') && folder(computer) != path) store.write(key(computer), path)
    }

    fun forget(computer: String) = store.write(key(computer), "")

    private fun key(computer: String) = "files.folder.$computer"
}
