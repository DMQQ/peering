package pl.dmq.peering.feature.settings

import pl.dmq.peering.session.relay.PlanStanding

data class SettingsUiState(
    val trustedHosts: List<TrustedHost> = emptyList(),
    /** The trusted Mac the user has asked to forget, awaiting confirmation. */
    val forgetTarget: TrustedHost? = null,
    val message: SettingsMessage? = null,
    val appVersion: String = "",
    val prefs: DevicePrefs = DevicePrefs(deviceName = ""),
    val deviceId: String = "",
    val plan: PlanStanding = PlanStanding.UNKNOWN,
)
