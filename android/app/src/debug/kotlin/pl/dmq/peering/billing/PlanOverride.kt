package pl.dmq.peering.billing

import android.content.Context

/** Debug builds only: stands in for the store's answer, since a test device has no Play Console products. */
class PlanOverride(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("peering_debug", Context.MODE_PRIVATE)

    /** True acts as Pro, false as Free, null follows the store. */
    var hasPlan: Boolean?
        get() = if (preferences.contains(KEY)) preferences.getBoolean(KEY, false) else null
        set(value) {
            preferences.edit().apply { if (value == null) remove(KEY) else putBoolean(KEY, value) }.apply()
        }

    private companion object {
        const val KEY = "planOverride"
    }
}
