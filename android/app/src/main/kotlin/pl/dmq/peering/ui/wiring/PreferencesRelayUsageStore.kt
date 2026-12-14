package pl.dmq.peering.ui.wiring

import android.content.SharedPreferences
import pl.dmq.peering.feature.paywall.RelayUsageCodec
import pl.dmq.peering.feature.paywall.RelayUsageRecord
import pl.dmq.peering.feature.paywall.RelayUsageStore

/** The relay time record in preferences, as one line. A value that does not parse counts as no record. */
internal class PreferencesRelayUsageStore(
    private val preferences: SharedPreferences,
    private val writes: PreferenceWrites,
) : RelayUsageStore {
    init {
        // An earlier build kept the record under this key; nothing reads it now.
        if (preferences.contains(LEGACY_KEY)) writes.save(preferences) { remove(LEGACY_KEY) }
    }

    override fun load(): RelayUsageRecord = RelayUsageCodec.decode(preferences.getString(KEY_USAGE, null))

    override fun save(record: RelayUsageRecord) {
        writes.save(preferences) { putString(KEY_USAGE, RelayUsageCodec.encode(record)) }
    }

    private companion object {
        const val KEY_USAGE = "relay_usage_v2"
        const val LEGACY_KEY = "relay_usage"
    }
}
