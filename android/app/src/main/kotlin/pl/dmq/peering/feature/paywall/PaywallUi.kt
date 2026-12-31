package pl.dmq.peering.feature.paywall

import pl.dmq.peering.billing.BillingUnavailable

enum class PurchaseState {
    IDLE,
    PURCHASING,
    AWAITING_APPROVAL,
    PURCHASED,
    CANCELLED,
    FAILED,
}

enum class RestoreState {
    IDLE,
    RESTORING,
    RESTORED,
    NOTHING_TO_RESTORE,
    FAILED,
}

data class PaywallUi(
    val loading: Boolean = true,
    val products: List<PaywallProduct> = emptyList(),
    val loadFailed: Boolean = false,
    val unavailable: BillingUnavailable? = null,
    val selected: PlanOffer? = null,
    val entitled: Boolean = false,
    val purchase: PurchaseState = PurchaseState.IDLE,
    val restore: RestoreState = RestoreState.IDLE,
) {
    /** Null when there is no free trial or this account has used it. */
    val freeTrialDays: Int? get() = products.firstOrNull { it.offer == PlanOffer.MONTHLY }?.freeTrialDays

    val canBuy: Boolean get() = !entitled && selected != null && !isAskingStore

    val canRestore: Boolean get() = !isAskingStore

    private val isAskingStore: Boolean get() = purchase == PurchaseState.PURCHASING || restore == RestoreState.RESTORING
}

/** Why the paywall was opened. The copy for each is chosen by the screen. */
sealed interface PaywallReason {
    data object Upgrade : PaywallReason

    /** No plan: the app connects to nothing until something is bought. */
    data object Trial : PaywallReason

    data object FirstSession : PaywallReason

    data object RelayTimeSpent : PaywallReason

    data class RunningLow(val remainingSeconds: Long) : PaywallReason
}
