package pl.dmq.peering.billing

import android.content.Context

/** A release build has no override: the store's answer is the only one. */
class PlanOverride(@Suppress("UNUSED_PARAMETER") context: Context) {
    var hasPlan: Boolean?
        get() = null
        set(@Suppress("UNUSED_PARAMETER") value) = Unit
}
