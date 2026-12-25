package pl.dmq.peering.ui.wiring

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import pl.dmq.peering.AppGraph

/** What the secure storage could not give back: the paired computers, or this phone's own key. */
internal class StorageHealth(private val graph: AppGraph, private val scope: CoroutineScope) {
    var pairingsNotice by mutableStateOf(false)
        private set

    /** The pairings can never be read again, so resetting them is the way on. */
    var pairingsDamaged by mutableStateOf(false)
        private set

    /** Without a key nothing can be paired or dialled until a later launch gets one. */
    var identityMissing by mutableStateOf(false)
        private set

    init {
        // Both read the Keystore, which is too slow for the main thread.
        scope.launch(Dispatchers.Default) {
            identityMissing = !graph.hasIdentity()
            pairingsDamaged = graph.pairingsDamaged()
            if (graph.takePairingsUnreadable()) pairingsNotice = true
        }
    }

    fun dismissPairingsNotice() {
        pairingsNotice = false
    }

    fun resetPairings() {
        scope.launch(Dispatchers.Default) {
            if (!graph.resetDamagedPairings()) return@launch
            pairingsDamaged = false
            pairingsNotice = false
        }
    }
}
