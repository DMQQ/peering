package pl.dmq.peering.feature.remote

import androidx.compose.runtime.compositionLocalOf

/** A dot reads as the picker draws it: filled for up, hollow for not known, and caution for reconnecting, which is neither. */
enum class TabDot { READY, RECONNECTING, UNKNOWN }

data class SessionTabUi(val name: String, val dot: TabDot, val isShown: Boolean, val onSelect: () -> Unit, val onClose: () -> Unit)

data class ClosedComputer(val name: String, val onOpen: () -> Unit)

data class SessionTabsUi(val tabs: List<SessionTabUi>, val others: List<ClosedComputer>)

/** Null where there is only ever one session. */
internal val LocalSessionTabs = compositionLocalOf<SessionTabsUi?> { null }
