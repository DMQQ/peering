package pl.dmq.peering.session.screen

import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.storage.StoredSlot
import pl.dmq.peering.wire.HostSettings

/**
 * What each computer last said its settings are, for showing them while it is not connected. The settings screen is mostly
 * seen with no session, and with nothing remembered it showed every switch off, whatever the computer had.
 */
class ReportedHostSettings(store: KeyValueStore) {
    private val slot = StoredSlot(store, "reported-host-settings", MapSerializer(String.serializer(), HostSettings.serializer()))

    fun of(hostId: String): HostSettings? = slot.valueOr(emptyMap())[hostId]

    fun remember(hostId: String, settings: HostSettings) {
        if (of(hostId) != settings) slot.update(emptyMap()) { it + (hostId to settings) }
    }

    fun forget(hostId: String) {
        if (of(hostId) != null) slot.update(emptyMap()) { it - hostId }
    }
}
