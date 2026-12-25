package pl.dmq.peering.feature.remote

import android.os.SystemClock
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import pl.dmq.peering.session.screen.shortcuts.SuggestionContext
import pl.dmq.peering.wire.Modifiers

/** The Shortcuts panel wired to the session. */
@Composable
internal fun ShortcutsPanelContent(context: PanelContext, macros: List<Macro>, latches: Map<StickyModifier, ModifierLatch>) {
    val typed by context.keyboard.typedPreview.collectAsState()
    ShortcutsPanel(
        ShortcutsContent(
            profile = ApplicationProfiles.forBundle(context.state.sourceBundleId),
            suggestions = suggestedKeys(suggestionContext(context.state, context.screen.keyboardShown).takeIf { context.prefs.suggestsActions }),
            macros = macros,
            latches = latches,
            typed = if (context.screen.keyboardShown) typed else "",
            windowsHost = context.state.windowsHost,
        ),
        shortcutsActions(context),
    )
}

private fun shortcutsActions(context: PanelContext) = ShortcutsActions(
    onKey = context.actions::sendKey,
    onTopRowAction = { code -> context.actions.sendKey(code, Modifiers.TOP_ROW_ACTION) },
    onModifierPress = context.keyboard::onModifierPress,
    onModifierLift = { context.keyboard.onModifierLift(it, SystemClock.uptimeMillis()) },
    onCombo = context.keyboard::sendCombo,
    onDelete = context.keyboard::onSoftKeyboardDelete,
    onEnter = context.keyboard::pressEnter,
    onEditMacros = { context.screen.macrosOpen = true },
)

internal fun suggestionContext(state: RemoteUiState, keyboardShown: Boolean): SuggestionContext? {
    val watched = state.catalog?.let { it.displays + it.applications + it.windows }
        ?.firstOrNull { it.source == state.chosenSource }
        ?.let { SuggestionContext.Watched(it.kind, it.title, it.subtitle, it.bundleIdentifier) }
    return SuggestionContext.choose(watched, state.frontmostApp, keyboardShown || state.hostTextFocus?.isEditable == true)
}
