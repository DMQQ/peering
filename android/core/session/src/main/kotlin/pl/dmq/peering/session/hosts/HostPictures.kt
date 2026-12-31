package pl.dmq.peering.session.hosts

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.storage.StoredSlot

/** What one computer said it is, and the picture the person picked over it. */
@Serializable
data class HostPicture(val model: String? = null, val isWindows: Boolean = false, private val pick: String? = null) {
    val automatic: ComputerFrame get() = ComputerFrame.of(model, isWindows)

    /** Null while the picture follows the model. */
    val picked: ComputerFrame? get() = ComputerFrame.entries.firstOrNull { it.name == pick }

    val shown: ComputerFrame get() = picked ?: automatic

    fun picking(frame: ComputerFrame?) = copy(pick = frame?.name)
}

/** What each paired computer is drawn as, by device ID. */
class HostPictures(store: KeyValueStore) {
    private val slot = StoredSlot(store, KEY, MapSerializer(String.serializer(), HostPicture.serializer()), Json { ignoreUnknownKeys = true })
    private val entries = MutableStateFlow(slot.valueOr(emptyMap()))

    val known: StateFlow<Map<String, HostPicture>> = entries.asStateFlow()

    /** A host that names no model keeps the one it named before: it went back to an older app, not to another computer. */
    fun remember(hostId: String, model: String?, isWindows: Boolean) {
        val named = model?.trim()?.take(LONGEST_MODEL)?.ifEmpty { null }
        change(hostId) { it.copy(model = named ?: it.model, isWindows = isWindows) }
    }

    /** Null goes back to the computer the host says it is. */
    fun pick(hostId: String, frame: ComputerFrame?) = change(hostId) { it.picking(frame) }

    @Synchronized
    fun forget(hostId: String) {
        if (hostId in entries.value) slot.update(emptyMap()) { it - hostId }?.let { entries.value = it }
    }

    @Synchronized
    private fun change(hostId: String, change: (HostPicture) -> HostPicture) {
        val before = entries.value[hostId] ?: HostPicture()
        val after = change(before)
        if (after != before) slot.update(emptyMap()) { it + (hostId to after) }?.let { entries.value = it }
    }

    private companion object {
        const val KEY = "host-pictures"

        /** Longer than any product name. The text comes from the other end. */
        const val LONGEST_MODEL = 80
    }
}
