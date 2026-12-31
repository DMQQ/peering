package pl.dmq.peering.ui

import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import pl.dmq.peering.feature.paywall.PaywallRoute
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.wiring.StorePaywallBilling
import pl.dmq.peering.ui.wiring.findActivity

/** The one paywall sheet of the app, over whatever asked for it. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PaywallHost(wiring: FeatureWiring) {
    val reason by wiring.gate.paywall.collectAsState()
    val plan by wiring.plan.collectAsState()
    val shown = reason ?: return
    val dismiss = { wiring.gate.paywall.value = null }
    val context = LocalContext.current
    ModalBottomSheet(
        onDismissRequest = dismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = PeeringColors.backdrop,
        dragHandle = null,
        contentWindowInsets = { WindowInsets(0, 0, 0, 0) },
    ) {
        PaywallRoute(
            billing = remember(wiring) { StorePaywallBilling(wiring.billing) { context.findActivity() } },
            allowance = wiring.relayAllowance.allowance,
            reason = shown,
            plan = plan,
            startsWithAllowanceNotice = false,
            onDismiss = dismiss,
        )
    }
}
