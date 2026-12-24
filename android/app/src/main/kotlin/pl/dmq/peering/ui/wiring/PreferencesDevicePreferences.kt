package pl.dmq.peering.ui.wiring

import android.content.SharedPreferences
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import pl.dmq.peering.feature.remote.InputMode
import pl.dmq.peering.feature.remote.KeyboardMode
import pl.dmq.peering.feature.settings.DevicePreferences
import pl.dmq.peering.feature.settings.DevicePrefs
import pl.dmq.peering.feature.settings.POINTER_SPEEDS

/** [DevicePreferences] over one SharedPreferences file. An unreadable value falls back to its default. */
internal class PreferencesDevicePreferences(
    private val preferences: SharedPreferences,
    defaultName: String,
) : DevicePreferences {
    private val state = MutableStateFlow(load(defaultName))

    override val prefs: StateFlow<DevicePrefs> = state.asStateFlow()

    override fun update(change: (DevicePrefs) -> DevicePrefs): Boolean {
        val next = change(state.value)
        val saved = preferences.edit()
            .putString(NAME, next.deviceName)
            .putString(INTERACTION, next.interaction.name)
            .putBoolean(FILLS, next.fillsScreen)
            .putString(KEYBOARD, next.keyboardMode.name)
            .putBoolean(HIDES_PANEL, next.hidesPanelAfterSelect)
            .putBoolean(ALLOWS_RELAY, next.allowsRelay)
            .putBoolean(PLAYS_SOUND, next.playsComputerSound)
            .putBoolean(KEEPS_SESSION, next.keepsSessionInBackground)
            .putBoolean(NOTIFIES, next.notifies)
            .putBoolean(OPENS_KEYBOARD, next.opensKeyboardForTextFields)
            .putBoolean(ZOOMS_TO_TEXT_FIELDS, next.zoomsToTextFields)
            .putBoolean(ASKS_HOW_TO_USE, next.asksHowToUse)
            .putFloat(POINTER_SPEED, next.pointerSpeed.toFloat())
            .putBoolean(SUGGESTS_ACTIONS, next.suggestsActions)
            .putBoolean(SHOWS_PING, next.showsPing)
            .putBoolean(SHOWS_VIDEO_STATS, next.showsVideoStats)
            .putBoolean(SEEN_LANDSCAPE_HINT, next.hasSeenLandscapeHint)
            .commit()
        if (saved) state.value = next
        return saved
    }

    private fun load(defaultName: String) = DevicePrefs(
        deviceName = preferences.getString(NAME, null)?.takeIf { it.isNotBlank() } ?: defaultName,
        interaction = enumOf(INTERACTION, InputMode.DIRECT).let { if (it == InputMode.TRACKPAD) InputMode.DIRECT else it },
        fillsScreen = preferences.getBoolean(FILLS, false),
        keyboardMode = enumOf(KEYBOARD, KeyboardMode.UNICODE),
        hidesPanelAfterSelect = preferences.getBoolean(HIDES_PANEL, true),
        allowsRelay = preferences.getBoolean(ALLOWS_RELAY, true),
        playsComputerSound = preferences.getBoolean(PLAYS_SOUND, true),
        keepsSessionInBackground = preferences.getBoolean(KEEPS_SESSION, true),
        notifies = preferences.getBoolean(NOTIFIES, true),
        opensKeyboardForTextFields = preferences.getBoolean(OPENS_KEYBOARD, true),
        zoomsToTextFields = preferences.getBoolean(ZOOMS_TO_TEXT_FIELDS, true),
        asksHowToUse = preferences.getBoolean(ASKS_HOW_TO_USE, false),
        pointerSpeed = preferences.getFloat(POINTER_SPEED, 1f).toDouble().takeIf { it in POINTER_SPEEDS } ?: 1.0,
        suggestsActions = preferences.getBoolean(SUGGESTS_ACTIONS, true),
        showsPing = preferences.getBoolean(SHOWS_PING, false),
        showsVideoStats = preferences.getBoolean(SHOWS_VIDEO_STATS, false),
        hasSeenLandscapeHint = preferences.getBoolean(SEEN_LANDSCAPE_HINT, false),
    )

    private inline fun <reified T : Enum<T>> enumOf(key: String, default: T): T =
        enumValues<T>().firstOrNull { it.name == preferences.getString(key, null) } ?: default

    private companion object {
        const val ASKS_HOW_TO_USE = "asks_how_to_use"
        const val NAME = "device_name"
        const val INTERACTION = "interaction"
        const val FILLS = "fills_screen"
        const val KEYBOARD = "keyboard_mode"
        const val HIDES_PANEL = "hides_panel_after_select"
        const val ALLOWS_RELAY = "allows_relay"
        const val PLAYS_SOUND = "plays_computer_sound"
        const val KEEPS_SESSION = "keeps_session_in_background"
        const val NOTIFIES = "notifies"
        const val OPENS_KEYBOARD = "opens_keyboard_for_text_fields"
        const val ZOOMS_TO_TEXT_FIELDS = "zooms_to_text_fields"
        const val POINTER_SPEED = "pointer_speed"
        const val SUGGESTS_ACTIONS = "suggests_actions"
        const val SHOWS_PING = "shows_ping"
        const val SHOWS_VIDEO_STATS = "shows_video_stats"
        const val SEEN_LANDSCAPE_HINT = "seen_landscape_hint"
    }
}
