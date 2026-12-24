package pl.dmq.peering.feature.onboarding

import android.content.pm.ApplicationInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import pl.dmq.peering.feature.paywall.PaywallBilling
import pl.dmq.peering.feature.paywall.PaywallPresenter

/**
 * The first run. [requiresPurchase] puts the paywall at its end, and not yet knowing counts as owing. [onFinished]
 * runs once the user finishes, after the store has recorded it; the caller then shows the rest of the app.
 */
@Composable
fun OnboardingRoute(
    store: FirstRunStore,
    billing: PaywallBilling,
    requiresPurchase: Boolean,
    onFinished: () -> Unit,
    modifier: Modifier = Modifier,
    startAt: Int = OnboardingPresenter.LANDING,
) {
    val presenter = remember(store) { OnboardingPresenter(store, startAt) }
    val scope = rememberCoroutineScope()
    val plans = remember(billing) { PaywallPresenter(billing, scope) }
    val ui by presenter.ui.collectAsState()
    LaunchedEffect(ui.completed) {
        if (ui.completed) onFinished()
    }
    val debuggable = LocalContext.current.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
    TourScreen(presenter, plans, endsOnPaywall = requiresPurchase || debuggable, canSkipPaywall = debuggable, modifier = modifier)
}
