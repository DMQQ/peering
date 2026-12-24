package pl.dmq.peering.feature.files

import pl.dmq.peering.session.files.FolderMemory

/** A browser for everyone over one computer's folders, which opens where it was last left on that computer. */
class PlainBrowsing(private val computer: () -> String?, private val memory: FolderMemory?) {
    fun lastFolder(): String? = computer()?.let { memory?.folder(it) }

    fun remember(path: String) {
        computer()?.let { memory?.remember(path, it) }
    }

    fun forget() {
        computer()?.let { memory?.forget(it) }
    }
}
