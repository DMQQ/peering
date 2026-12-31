package pl.dmq.peering.billing

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** A release build has no override: the store's answer is the only one. */
class PlanOverride(@Suppress("UNUSED_PARAMETER") context: Context) {
    val hasPlan: StateFlow<Boolean?> = MutableStateFlow(null)

    fun choose(@Suppress("UNUSED_PARAMETER") hasPlan: Boolean?) = Unit
}
