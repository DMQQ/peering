package pl.dmq.peering.ui

import android.content.Context
import android.content.pm.ApplicationInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import pl.dmq.peering.feature.settings.PrivacyMode
import pl.dmq.peering.wire.SetPrivacyMode
import pl.dmq.peering.feature.settings.MacHost
import pl.dmq.peering.feature.settings.PlanOverrideChoice
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.controller.changeHostSettings
import pl.dmq.peering.session.controller.refreshHostSettings
import androidx.compose.runtime.LaunchedEffect

internal val Context.isDebuggable: Boolean get() = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0

/** The connected computer's settings and this phone's stream choices. With no session, a choice is only kept. */
@Composable
internal fun rememberMacHost(wiring: FeatureWiring): MacHost {
    val active by wiring.holder.active.collectAsState()
    val controller = active?.controller
    val state = controller?.state?.collectAsState()?.value
    var changes by remember { mutableIntStateOf(0) }
    val choices = remember(changes, state?.hostSettings) { wiring.streamChoices.patch }
    val ready = state?.phase is SessionPhase.Ready
    LaunchedEffect(controller, ready) { if (ready) controller?.refreshHostSettings() }
    return MacHost(live = state?.hostSettings?.takeIf { ready }, choices = choices) { patch ->
        if (controller != null) controller.changeHostSettings(patch) else wiring.streamChoices.remember(patch)
        changes++
    }
}

/** Debug builds only: a release build's override is always empty and this row is not offered. */
@Composable
internal fun rememberPlanOverride(wiring: FeatureWiring): PlanOverrideChoice {
    var hasPlan by remember { mutableStateOf(wiring.planOverride.hasPlan) }
    return PlanOverrideChoice(hasPlan) {
        wiring.planOverride.hasPlan = it
        hasPlan = it
    }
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
