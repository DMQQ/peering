package pl.dmq.peering.feature.settings

import androidx.annotation.StringRes
import pl.dmq.peering.R

@StringRes
internal fun StreamQuality.labelRes(): Int = when (this) {
    StreamQuality.Auto -> R.string.settings_quality_auto
    StreamQuality.Low -> R.string.settings_quality_low
    StreamQuality.Medium -> R.string.settings_quality_medium
    StreamQuality.High -> R.string.settings_quality_high
}

/** The menu's wording, which says what each level costs. */
@StringRes
internal fun StreamQuality.menuRes(): Int = when (this) {
    StreamQuality.Auto -> R.string.settings_quality_auto_menu
    StreamQuality.Low -> R.string.settings_quality_low_menu
    StreamQuality.Medium -> R.string.settings_quality_medium_menu
    StreamQuality.High -> R.string.settings_quality_high_menu
}

@StringRes
internal fun SettingsMessage.messageRes(): Int = when (this) {
    SettingsMessage.ForgetFailed -> R.string.settings_forget_failed
    SettingsMessage.PreferenceSaveFailed -> R.string.settings_preference_save_failed
}
