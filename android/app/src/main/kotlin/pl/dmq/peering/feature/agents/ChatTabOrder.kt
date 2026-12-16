package pl.dmq.peering.feature.agents

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import pl.dmq.peering.session.agent.AgentTabOrder

/**
 * The order a person put the open chats in on one Mac, kept across launches. The tab strip and the switcher grid both read
 * [applied], so a drag in one shows in the other. It rides on the folder recents store under a key of its own.
 */
class ChatTabOrder(private val store: FolderRecentsStore, hostID: String) {
    private val key = hostID + KEY_SUFFIX
    private val remembered = MutableStateFlow(store.load(key))

    val order: StateFlow<List<String>> = remembered.asStateFlow()

    fun applied(ids: List<String>): List<String> = AgentTabOrder.applied(remembered.value, ids)

    /** Keeps [ids] as the order, which the grid does when a drag ends. */
    fun remember(ids: List<String>) {
        if (ids == remembered.value) return
        remembered.value = ids
        store.save(key, ids)
    }

    private companion object {
        const val KEY_SUFFIX = "#chat-tab-order"
    }
}
