package pl.dmq.peering.session.files

import pl.dmq.peering.session.ports.KeyValueStore

/** The folder the files browser was last in, kept per computer so a reconnect lands there. */
class FolderMemory(private val store: KeyValueStore) {
    fun folder(hostId: String): String? = store.read(key(hostId))?.takeIf { it.startsWith('/') }

    fun remember(path: String, hostId: String) {
        if (path.startsWith('/') && folder(hostId) != path) store.write(key(hostId), path)
    }

    fun forget(hostId: String) = store.remove(key(hostId))

    private fun key(hostId: String) = "files.folder.$hostId"
}
