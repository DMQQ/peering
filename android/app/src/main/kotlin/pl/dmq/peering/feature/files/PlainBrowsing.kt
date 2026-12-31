package pl.dmq.peering.feature.files

import pl.dmq.peering.session.files.FolderMemory

/** A browser for everyone over one computer's folders, which opens where it was last left on that computer. */
class PlainBrowsing(private val hostId: () -> String?, private val memory: FolderMemory?) {
    fun lastFolder(): String? = hostId()?.let { memory?.folder(it) }

    fun remember(path: String) {
        hostId()?.let { memory?.remember(path, it) }
    }

    fun forget() {
        hostId()?.let { memory?.forget(it) }
    }
}
