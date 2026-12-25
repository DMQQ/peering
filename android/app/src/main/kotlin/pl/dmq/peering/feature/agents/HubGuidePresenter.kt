package pl.dmq.peering.feature.agents

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.delay
import pl.dmq.peering.session.ports.KeyValueStore

/**
 * Whether the first-run guide card shows: until it is dismissed once, then only when the help button brings it back.
 * A hub page floats its card ([isOpen]); an empty chat keeps it inline ([visible]).
 */
class HubGuidePresenter(private val store: KeyValueStore, private val key: String = KEY) {
    var visible by mutableStateOf(store.read(key) != SEEN)
        private set

    val offersHelp: Boolean get() = !visible

    var isOpen by mutableStateOf(false)
        private set

    /** The first time a page is seen its guide opens by itself, a moment after the page does. */
    suspend fun openIfUnseen() {
        if (!visible) return
        delay(OPENS_AFTER_MILLIS)
        if (visible) isOpen = true
    }

    fun toggle() {
        if (isOpen) close() else isOpen = true
    }

    /** Closing the floating card counts as having read it. */
    fun close() {
        isOpen = false
        dismiss()
    }

    fun dismiss() {
        visible = false
        store.write(key, SEEN)
    }

    fun reopen() {
        visible = true
    }

    companion object {
        private const val KEY = "agents_guide_seen"
        const val TERMINALS_KEY = "terminals_guide_seen"
        private const val SEEN = "1"
        private const val OPENS_AFTER_MILLIS = 700L
    }
}
