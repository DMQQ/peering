package pl.dmq.peering.ui.wiring

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import pl.dmq.peering.feature.files.PlainBrowsing
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.files.FolderMemory

/** The computer's Files screens of [active], which remember their last folder per computer. */
@Composable
internal fun rememberPlainBrowsing(active: ActiveSession): PlainBrowsing {
    val context = LocalContext.current
    return remember(active) {
        val preferences = context.getSharedPreferences("peering_files", Context.MODE_PRIVATE)
        val memory = FolderMemory(PreferencesKeyValueStore(preferences, context.preferenceWrites()))
        PlainBrowsing({ (active.controller.state.value.phase as? SessionPhase.Ready)?.hostName }, memory)
    }
}
