package pl.dmq.peering.ui.wiring

import android.content.SharedPreferences
import pl.dmq.peering.session.ports.KeyValueStore

/** [KeyValueStore] over one SharedPreferences file. Writes reach the disk on a background thread. */
internal class PreferencesKeyValueStore(
    private val preferences: SharedPreferences,
    private val writes: PreferenceWrites,
) : KeyValueStore {
    override fun read(key: String): String? = preferences.getString(key, null)

    override fun write(key: String, value: String) {
        writes.save(preferences) { putString(key, value) }
    }

    override fun remove(key: String) = writes.save(preferences) { remove(key) }
}
