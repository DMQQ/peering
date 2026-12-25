package pl.dmq.peering.widget

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.remember
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map

/** The snapshots the app writes and the widgets read, in their own preferences file so a widget never opens the app's. */
class WidgetStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun quickConnect(): QuickConnectSnapshot = WidgetCodec.decodeQuickConnect(preferences.getString(QUICK_CONNECT, null))

    fun agents(): AgentsSnapshot = WidgetCodec.decodeAgents(preferences.getString(AGENTS, null))

    fun routines(): RoutinesSnapshot = WidgetCodec.decodeRoutines(preferences.getString(ROUTINES, null))

    fun write(snapshot: RoutinesSnapshot) {
        preferences.edit().putString(ROUTINES, WidgetCodec.encode(snapshot)).apply()
    }

    fun write(snapshot: QuickConnectSnapshot) {
        preferences.edit().putString(QUICK_CONNECT, WidgetCodec.encode(snapshot)).apply()
    }

    fun write(snapshot: AgentsSnapshot) {
        preferences.edit().putString(AGENTS, WidgetCodec.encode(snapshot)).apply()
    }

    /** Emits on registration too, so a write between the first load and this is not missed. */
    private fun changes(): Flow<Unit> = callbackFlow {
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, _ -> trySend(Unit) }
        preferences.registerOnSharedPreferenceChangeListener(listener)
        trySend(Unit)
        awaitClose { preferences.unregisterOnSharedPreferenceChangeListener(listener) }
    }

    /**
     * What a widget draws, loaded again after every write. It has to be read inside the composition: `updateAll` does not
     * restart a `provideGlance` that is still running, so a value read before `provideContent` stays on screen.
     */
    @Composable
    internal fun <T> observe(load: WidgetStore.() -> T): T {
        val initial = remember { load() }
        val updates = remember { changes().map { load() }.flowOn(Dispatchers.IO) }
        return updates.collectAsState(initial).value
    }

    private companion object {
        const val FILE = "peering_widgets"
        const val QUICK_CONNECT = "quick_connect"
        const val AGENTS = "agents"
        const val ROUTINES = "routines"
    }
}
