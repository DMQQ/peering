package pl.dmq.peering.ui.wiring

import android.content.SharedPreferences
import pl.dmq.peering.feature.onboarding.FirstRunStore

internal class PreferencesFirstRunStore(private val preferences: SharedPreferences) : FirstRunStore {
    override fun isComplete(): Boolean = preferences.getBoolean(KEY_COMPLETE, false)

    override fun markComplete() {
        preferences.edit().putBoolean(KEY_COMPLETE, true).apply()
    }

    /** Whether the first-connection guide was put off with "I'll do this later". */
    fun isGuideDismissed(): Boolean = preferences.getBoolean(KEY_GUIDE_DISMISSED, false)

    fun dismissGuide() {
        preferences.edit().putBoolean(KEY_GUIDE_DISMISSED, true).apply()
    }

    fun reset() {
        preferences.edit().remove(KEY_COMPLETE).remove(KEY_GUIDE_DISMISSED).apply()
    }

    private companion object {
        const val KEY_COMPLETE = "first_run_complete"
        const val KEY_GUIDE_DISMISSED = "first_connection_dismissed"
    }
}
