package pl.dmq.peering.ui.wiring

import kotlinx.coroutines.flow.MutableStateFlow
import pl.dmq.peering.feature.paywall.PaywallReason

/** Every new connection passes here: without a plan it starts nothing and asks for the paywall. */
internal class ConnectGate(private val requiresPurchase: () -> Boolean) {
    /** The paywall the app should be showing, if any. */
    val paywall = MutableStateFlow<PaywallReason?>(null)

    fun <T : Any> dial(connect: () -> T): T? {
        if (requiresPurchase()) {
            paywall.value = PaywallReason.Trial
            return null
        }
        return connect()
    }
}
