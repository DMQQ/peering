package pl.dmq.peering.session.hosts

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.storage.StoredSlot

/** [HostDirectory] kept as one JSON map in [store]. A stored value that cannot be read starts the directory empty and is kept aside. */
class PersistedHostDirectory(store: KeyValueStore) : HostDirectory {
    private val slot = StoredSlot(store, KEY, MapSerializer(String.serializer(), KnownHost.serializer()), Json { ignoreUnknownKeys = true })
    private val entries = MutableStateFlow(slot.valueOr(emptyMap()))

    override val known: StateFlow<Map<String, KnownHost>> = entries.asStateFlow()

    @Synchronized
    override fun remember(hostId: String, name: String, path: SessionRecord.Path) {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return
        val next = KnownHost(trimmed, path)
        if (entries.value[hostId] == next) return
        replaceWith(entries.value + (hostId to next))
    }

    @Synchronized
    override fun forget(hostId: String) {
        if (hostId !in entries.value) return
        replaceWith(entries.value - hostId)
    }

    private fun replaceWith(next: Map<String, KnownHost>) {
        entries.value = next
        slot.save(next)
    }

    private companion object {
        const val KEY = "paired-host-names"
    }
}
