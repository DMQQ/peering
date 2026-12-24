package pl.dmq.peering.ui.nav

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import pl.dmq.peering.MainActivity
import pl.dmq.peering.PeeringApplication
import pl.dmq.peering.feature.remote.HubTab
import pl.dmq.peering.session.history.LastActivity
import pl.dmq.peering.session.history.LastActivityStore
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.PreferencesKeyValueStore

/** Keeps the chat or shell the hub is showing, so the home screen can offer it again; a closed one is dropped. */
@Composable
internal fun RecordLastActivity(active: ActiveSession, shown: HubTab?) {
    val hostId = active.target.hostId ?: return
    val context = LocalContext.current
    val store = remember(context) {
        val writes = (context.applicationContext as PeeringApplication).graph.preferenceWrites
        val preferences = context.getSharedPreferences(MainActivity.PREFERENCES_NAME, Context.MODE_PRIVATE)
        LastActivityStore(PreferencesKeyValueStore(preferences, writes))
    }
    val chats = active.controller.agentChat
    if (shown == HubTab.AGENTS && chats != null) {
        LaunchedEffect(chats) {
            val seen = mutableSetOf<String>()
            chats.state.collect { state ->
                store.load()?.takeIf { it.id in seen && state.session(it.id) == null }?.let { store.clear(it.id) }
                state.sessions.mapTo(seen) { it.id }
                val chat = state.selected ?: return@collect
                store.record(LastActivity.Kind.Chat, chat.id, hostId, chat.title)
            }
        }
    }
    val terminals = active.controller.terminals
    if (shown == HubTab.TERMINALS && terminals != null) {
        LaunchedEffect(terminals) {
            val seen = mutableSetOf<String>()
            terminals.state.collect { state ->
                store.load()?.takeIf { last -> last.id in seen && state.tabs.none { it.id == last.id } }?.let { store.clear(it.id) }
                state.tabs.mapTo(seen) { it.id }
                val tab = state.selected ?: return@collect
                store.record(LastActivity.Kind.Terminal, tab.id, hostId, tab.name)
            }
        }
    }
}

private fun LastActivityStore.record(kind: LastActivity.Kind, id: String, hostId: String, title: String) {
    val last = load()
    if (last?.id == id && last.title == title) return
    save(LastActivity(kind, id, hostId, title, System.currentTimeMillis() / 1000))
}
