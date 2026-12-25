package pl.dmq.peering.feature.agents

import androidx.compose.runtime.staticCompositionLocalOf

/** Set by the session's hub; null where nothing can show the computer's picture. */
val LocalWatchOnMac = staticCompositionLocalOf<((chatId: String) -> Unit)?> { null }
