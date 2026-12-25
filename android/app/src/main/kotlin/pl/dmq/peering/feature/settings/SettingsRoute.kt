package pl.dmq.peering.feature.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.connect.AppProtection
import pl.dmq.peering.ui.kit.TabScreen
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringBackdrop

/** What the Settings tab can ask the rest of the app to do. */
class SettingsActions(
    val onSeePlans: () -> Unit,
    val onGetHostApp: () -> Unit,
    /** Null outside debug builds, as on the iPhone. */
    val onShowIntroduction: (() -> Unit)?,
    val onOpenDock: () -> Unit,
    val onShowTips: () -> Unit,
    /** Null unless the stored pairings are damaged. */
    val onResetPairings: (() -> Unit)?,
    val onReportIssue: (SettingsUiState) -> Unit,
    val onOpenWebPage: (String) -> Unit,
    val onOpenLicences: () -> Unit,
    /** The header of an export and the attachment of a report. */
    val diagnostics: (SettingsUiState) -> String,
    val logs: LogActions,
    /** The user turned notifications on: ask for the permission if it is missing. */
    val onNotificationsTurnedOn: () -> Unit,
    /** The connected computer has to be told again. */
    val protection: AppProtection,
)

/** The Settings tab: its cards in the iPhone's order. */
@Composable
fun SettingsRoute(
    presenter: SettingsPresenter,
    hostSettings: HostSettingsPort,
    privacy: PrivacyMode?,
    planOverride: PlanOverrideChoice?,
    actions: SettingsActions,
    modifier: Modifier = Modifier,
) {
    val state by presenter.state.collectAsState()
    val shown = SettingsSection.entries
        .filter { it != SettingsSection.Trusted || state.trustedHosts.isNotEmpty() }
        .filter { it != SettingsSection.DamagedPairings || actions.onResetPairings != null }
        .filter { it != SettingsSection.Developer || planOverride != null }
    TabScreen(
        title = stringResource(R.string.settings_title),
        detail = stringResource(R.string.settings_detail),
        modifier = modifier.peeringBackdrop(),
    ) {
        state.message?.let {
            Text(stringResource(it.messageRes()), style = PeeringText.footnote, color = PeeringColors.danger)
        }
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(30.dp)) {
            shown.forEach { section ->
                when (section) {
                    SettingsSection.MacHost -> {
                        val form by hostSettings.form.collectAsState()
                        LaunchedEffect(hostSettings, form.canChange) { hostSettings.refresh() }
                        MacHostCard(form, hostSettings::change)
                    }
                    SettingsSection.Developer -> planOverride?.let { DeveloperCard(it) }
                    else -> SectionCard(section, state, privacy, presenter, actions)
                }
            }
        }
    }
    if (state.forgetTarget != null) {
        ForgetConfirmDialog(onConfirm = presenter::confirmForget, onDismiss = presenter::cancelForget)
    }
}

@Composable
private fun SectionCard(
    section: SettingsSection,
    state: SettingsUiState,
    privacy: PrivacyMode?,
    presenter: SettingsPresenter,
    actions: SettingsActions,
) {
    when (section) {
        SettingsSection.Device -> DeviceCard(state.prefs.deviceName, presenter::setDeviceName)
        SettingsSection.Controls -> SessionControlsCard(state.prefs, presenter, actions.onOpenDock)
        SettingsSection.RemoteAccess -> RemoteAccessCard(state, privacy, presenter::setAllowsRelay, actions.onSeePlans)
        SettingsSection.Security -> SecurityCard(actions.protection)
        SettingsSection.Background -> BackgroundCard(state.prefs, presenter, actions.onNotificationsTurnedOn)
        SettingsSection.Trusted -> TrustedHostsCard(state.trustedHosts, presenter::requestForget)
        SettingsSection.DamagedPairings -> actions.onResetPairings?.let { DamagedPairingsCard(it) }
        SettingsSection.Identity -> IdentityCard(state.deviceId, state.trustedHosts.size)
        SettingsSection.Help -> HelpCard(actions, state)
        SettingsSection.About -> AboutCard(actions, state.appVersion)
        SettingsSection.MacHost, SettingsSection.Developer -> Unit
    }
}
