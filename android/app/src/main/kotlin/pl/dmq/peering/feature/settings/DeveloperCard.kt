package pl.dmq.peering.feature.settings

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.BugReport
import androidx.compose.runtime.Composable
import pl.dmq.peering.ui.kit.ControlPicker
import pl.dmq.peering.ui.kit.ControlsCard

/** Debug builds only: which plan the app behaves as holding, past the store. Its words are not translated. */
data class PlanOverrideChoice(val hasPlan: Boolean?, val choose: (Boolean?) -> Unit)

@Composable
internal fun DeveloperCard(plan: PlanOverrideChoice) {
    ControlsCard("Developer") {
        ControlPicker(
            title = "Plan",
            icon = Icons.Outlined.BugReport,
            selected = plan.hasPlan,
            options = listOf(null, false, true),
            optionTitle = { if (it == null) "Real" else if (it) "Pro" else "Free" },
            onSelect = plan.choose,
        )
    }
}
