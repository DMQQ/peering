package pl.dmq.peering.ui

import android.content.Context
import android.content.pm.ApplicationInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import pl.dmq.peering.feature.settings.PrivacyMode
import pl.dmq.peering.wire.SetPrivacyMode
import pl.dmq.peering.feature.settings.PlanOverrideChoice
import pl.dmq.peering.session.controller.SessionPhase

internal val Context.isDebuggable: Boolean get() = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0

/** Debug builds only: a release build's override is always empty and this row is not offered. */
@Composable
internal fun rememberPlanOverride(wiring: FeatureWiring): PlanOverrideChoice {
    val hasPlan by wiring.planOverride.hasPlan.collectAsState()
    return PlanOverrideChoice(hasPlan, wiring.planOverride::choose)
}

@Composable
internal fun rememberPrivacyMode(wiring: FeatureWiring): PrivacyMode? {
    val active = wiring.holder.active.collectAsState().value ?: return null
    if (active.controller.state.collectAsState().value.phase !is SessionPhase.Ready) return null
    return PrivacyMode(active.privacyMode) {
        active.privacyMode = it
        active.controller.send(SetPrivacyMode(it))
    }
}
