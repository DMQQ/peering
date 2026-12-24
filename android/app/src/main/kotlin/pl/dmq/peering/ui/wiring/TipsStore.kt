package pl.dmq.peering.ui.wiring

import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

private const val CONNECT_SEEN = "has_seen_tour_connect"

/** Which first-run tips have been read. "Show tips again" owes them all again. */
internal class TipsStore(private val preferences: SharedPreferences) {
    var connectDue by mutableStateOf(!preferences.getBoolean(CONNECT_SEEN, false))
        private set

    fun connectSeen() = set(seen = true)

    fun reset() = set(seen = false)

    private fun set(seen: Boolean) {
        preferences.edit().putBoolean(CONNECT_SEEN, seen).apply()
        connectDue = !seen
    }
}
