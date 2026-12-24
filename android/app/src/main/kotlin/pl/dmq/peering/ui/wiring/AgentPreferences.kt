package pl.dmq.peering.ui.wiring

import pl.dmq.peering.session.ports.KeyValueStore

/** What agent chats keep on this phone and how it wants to be alerted, read by every session. */
internal class AgentPreferences(val store: KeyValueStore, val decisionsOnly: () -> Boolean)
