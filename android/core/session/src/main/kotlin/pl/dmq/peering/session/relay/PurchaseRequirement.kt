package pl.dmq.peering.session.relay

/** Who has to buy before connecting: everyone without a plan. */
object PurchaseRequirement {
    /** [hasPlan] is null until the store has answered, so a subscriber is never stopped by a slow launch. */
    fun applies(hasPlan: Boolean?): Boolean = hasPlan == false
}
