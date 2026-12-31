package pl.dmq.peering.billing

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Debug builds only: stands in for the store's answer, since a test device has no Play Console products. */
class PlanOverride(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("peering_debug", Context.MODE_PRIVATE)

    /** True acts as Pro, false as Free, null follows the store. */
    val hasPlan: StateFlow<Boolean?> get() = chosen
    private val chosen = MutableStateFlow(if (preferences.contains(KEY)) preferences.getBoolean(KEY, false) else null)

    fun choose(hasPlan: Boolean?) {
        preferences.edit().apply { if (hasPlan == null) remove(KEY) else putBoolean(KEY, hasPlan) }.apply()
        chosen.value = hasPlan
    }

    private companion object {
        const val KEY = "planOverride"
    }
}
