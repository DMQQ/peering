package pl.dmq.peering.session.screen.dock

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import pl.dmq.peering.session.ports.KeyValueStore

/** The one dock layout: the editor writes it and the live dock follows [layout]. Not thread safe. */
class DockLayoutStore(private val store: KeyValueStore) {
    private val current = MutableStateFlow(DockLayout.fromStored(store.read(DockLayout.STORAGE_KEY)))
    val layout: StateFlow<DockLayout> = current.asStateFlow()

    fun change(edit: (DockLayout) -> DockLayout) {
        val next = edit(current.value)
        store.write(DockLayout.STORAGE_KEY, next.stored)
        current.value = next
    }

    fun reset() = change { DockLayout() }
}
