package pl.dmq.peering.session.history

import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.ports.KeyValueStore

/** The computer a fresh launch puts back: the one whose session was still open when the app went away (SessionModel+Resume.swift). */
class LaunchResume(private val store: KeyValueStore) {
    fun opened(hostId: String) = store.write(KEY, hostId)

    /** Ended on purpose. */
    fun ended() = store.remove(KEY)

    fun forget(hostId: String) {
        if (store.read(KEY) == hostId) ended()
    }

    /** A lost connection is what the system does to a backgrounded app, so only other failures give the computer up. */
    fun failed(reason: SessionFailure) {
        if (reason != SessionFailure.ConnectionLost) ended()
    }

    fun hostToResume(pairedHostIds: Collection<String>): String? = store.read(KEY)?.takeIf { it in pairedHostIds }

    private companion object {
        const val KEY = "resume-host"
    }
}
