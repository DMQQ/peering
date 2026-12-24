package pl.dmq.peering.ui

import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.feature.onboarding.DOWNLOAD_URL
import pl.dmq.peering.feature.paywall.PaywallReason
import pl.dmq.peering.feature.settings.LegalDocument
import pl.dmq.peering.feature.settings.LegalPageScreen
import pl.dmq.peering.feature.settings.SettingsActions
import pl.dmq.peering.feature.settings.SettingsPresenter
import pl.dmq.peering.feature.settings.SettingsRoute
import pl.dmq.peering.ui.kit.DepthTransition
import pl.dmq.peering.ui.nav.LocalRootChrome
import pl.dmq.peering.ui.nav.PeeringDestination
import pl.dmq.peering.ui.wiring.composeEmail
import pl.dmq.peering.ui.wiring.openWebPage
import pl.dmq.peering.ui.wiring.shareText
import pl.dmq.peering.ui.wiring.rememberAppProtection

private const val SUPPORT_ADDRESS = "support@getpeering.app"

/** The Settings tab: its preferences, the plans it can open, and the legal pages opened over it in the app. */
@Composable
internal fun SettingsTab(wiring: FeatureWiring) {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var legal by rememberSaveable { mutableStateOf<LegalDocument?>(null) }
    val version = remember(context) { context.packageManager.getPackageInfo(context.packageName, 0).versionName.orEmpty() }
    val presenter = remember(wiring, scope) {
        SettingsPresenter(
            trusted = wiring.trusted,
            devicePrefs = wiring.devicePrefs,
            deviceId = wiring.deviceId,
            paidRelay = wiring.billing.paidRelay,
            appVersion = version,
            scope = scope,
        )
    }
    val actions = rememberSettingsActions(wiring, version, onOpenLegal = { legal = it }, onSeePlans = { wiring.gate.paywall.value = PaywallReason.Upgrade })
    BackHandler(enabled = legal != null) { legal = null }
    val page = legal?.let { SettingsPage.Legal(it) } ?: SettingsPage.Root
    DepthTransition(state = page, depth = { if (it == SettingsPage.Root) 0 else 1 }, label = "settingsPage") { shown ->
        SettingsPageContent(shown, wiring, presenter, actions)
    }
}

@Composable
private fun rememberSettingsActions(
    wiring: FeatureWiring,
    version: String,
    onOpenLegal: (LegalDocument) -> Unit,
    onSeePlans: () -> Unit,
): SettingsActions {
    val context = LocalContext.current
    val chrome = LocalRootChrome.current
    val logs = rememberLogActions()
    val build = remember(context) { context.packageManager.getPackageInfo(context.packageName, 0).longVersionCode.toString() }
    val reportSubject = stringResource(R.string.settings_report_subject)
    val reportBody = stringResource(R.string.settings_report_body, "$version ($build)", Build.VERSION.RELEASE)
    return SettingsActions(
        onOpenLicences = { onOpenLegal(LegalDocument.OpenSource) },
        onSeePlans = onSeePlans,
        onGetHostApp = { context.openWebPage(DOWNLOAD_URL) },
        onShowIntroduction = if (context.isDebuggable) {
            {
                wiring.firstRun.reset()
                chrome.open(PeeringDestination.Connect)
            }
        } else {
            null
        },
        onShowTips = {
            wiring.tips.reset()
            chrome.open(PeeringDestination.Connect)
        },
        onReportIssue = { state ->
            val attachment = context.writeShared("diagnostics.txt", diagnostics(wiring, state, build))
            context.composeEmail(SUPPORT_ADDRESS, reportSubject, reportBody, attachment)
        },
        onOpenWebPage = { context.openWebPage(it) },
        onNotificationsTurnedOn = wiring.background.permission::onNotificationsTurnedOn,
        diagnostics = { diagnostics(wiring, it, build) },
        logs = logs,
        onDecisionsOnlyChanged = { wiring.holder.active.value?.controller?.agentChat?.sendAlertPreference() },
        protection = rememberAppProtection(),
    )
}

@Composable
private fun SettingsPageContent(
    shown: SettingsPage,
    wiring: FeatureWiring,
    presenter: SettingsPresenter,
    actions: SettingsActions,
) {
    val context = LocalContext.current
    when (shown) {
        is SettingsPage.Legal -> LegalPageScreen(document = shown.document)
        SettingsPage.Root -> SettingsRoute(
            presenter = presenter,
            macHost = rememberMacHost(wiring),
            privacy = rememberPrivacyMode(wiring),
            planOverride = if (context.isDebuggable) rememberPlanOverride(wiring) else null,
            actions = actions,
        )
    }
}

private sealed interface SettingsPage {
    data object Root : SettingsPage
    data class Legal(val document: LegalDocument) : SettingsPage
}
