package pl.dmq.peering.session.history

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.ports.KeyValueStore

class LastActivityTest {
    private val store = LastActivityStore(
        object : KeyValueStore {
            private val values = mutableMapOf<String, String>()
            override fun read(key: String) = values[key]
            override fun write(key: String, value: String) {
                values[key] = value
            }
        },
    )
    private val chat = LastActivity(LastActivity.Kind.Chat, "c1", "mac", "Fix the build", openedAtSeconds = 1_000)

    @Test
    fun itIsOfferedForThreeDaysAndNotAfter() {
        store.save(chat)
        assertEquals(chat, store.toResume(1_000 + 3 * 86_400 - 1, listOf("mac")))
        assertEquals(null, store.toResume(1_000 + 3 * 86_400, listOf("mac")))
    }

    @Test
    fun aForgottenComputerHidesIt() {
        store.save(chat)
        assertEquals(null, store.toResume(1_001, listOf("other")))
    }

    @Test
    fun onlyClosingThatOneClearsIt() {
        store.save(chat)
        store.clear("c2")
        assertEquals(chat, store.load())
        store.clear("c1")
        assertEquals(null, store.load())
    }
}
