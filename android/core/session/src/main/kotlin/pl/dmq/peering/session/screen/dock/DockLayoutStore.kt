package pl.dmq.peering.session.screen.dock

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.storage.StoredSlot

/**
 * The one dock layout: the editor writes it and the live dock follows [layout]. A stored layout that cannot be read
 * starts fresh and is kept aside. Not thread safe.
 */
class DockLayoutStore(store: KeyValueStore) {
    private val slot = StoredSlot(store, DockLayout.STORAGE_KEY, DockLayout.serializer())
    private val current = MutableStateFlow(slot.valueOr(DockLayout()).joiningArrows())
    val layout: StateFlow<DockLayout> = current.asStateFlow()

    fun change(edit: (DockLayout) -> DockLayout) {
        val next = edit(current.value)
        slot.save(next)
        current.value = next
    }

    fun reset() = change { DockLayout() }
}
