package pl.dmq.peering.feature.onboarding

import android.content.pm.ApplicationInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import pl.dmq.peering.feature.paywall.PaywallBilling
import pl.dmq.peering.feature.paywall.PaywallPresenter
import pl.dmq.peering.session.relay.PlanStanding

/**
 * The first run. Someone known to have no plan gets the paywall at its end. Not while Play has not answered: counted as
 * owing, a store that never answered left a subscriber on a page with no way past it, and the dial asks again.
 * [onFinished] runs once the user finishes, after the store has recorded it; the caller then shows the rest of the app.
 */
@Composable
fun OnboardingRoute(
    store: FirstRunStore,
    billing: PaywallBilling,
    plan: PlanStanding,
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
    var reachedPaywall by rememberSaveable { mutableStateOf(false) }
    val pages = TourPages(
        steps = onboardingPages.size,
        owesPaywall = plan.mustBuy || debuggable,
        reachedPaywall = reachedPaywall,
        hasBought = plan == PlanStanding.PAID,
    )
    LaunchedEffect(ui.page) { if (pages.isPaywall(ui.page)) reachedPaywall = true }
    TourScreen(presenter, plans, pages, canSkipPaywall = debuggable, modifier = modifier)
}
