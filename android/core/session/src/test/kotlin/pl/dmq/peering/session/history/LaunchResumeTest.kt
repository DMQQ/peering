package pl.dmq.peering.session.history

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.ports.KeyValueStore

class LaunchResumeTest {
    private val store = object : KeyValueStore {
        val values = mutableMapOf<String, String>()
        override fun read(key: String) = values[key]
        override fun write(key: String, value: String) {
            values[key] = value
        }
    }
    private val resume = LaunchResume(store)

    @Test
    fun theComputerThatWasOpenIsDialledAgainWhileItIsStillPaired() {
        resume.opened("studio")
        assertEquals("studio", LaunchResume(store).hostToResume(listOf("studio", "mini")))
        assertNull(resume.hostToResume(listOf("mini")))
    }

    @Test
    fun aSessionThePersonEndedIsNotPutBack() {
        resume.opened("studio")
        resume.ended()
        assertNull(resume.hostToResume(listOf("studio")))
    }

    @Test
    fun aLostConnectionIsPutBackButARefusalIsNot() {
        resume.opened("studio")
        resume.failed(SessionFailure.ConnectionLost)
        assertEquals("studio", resume.hostToResume(listOf("studio")))
        resume.failed(SessionFailure.Quota)
        assertNull(resume.hostToResume(listOf("studio")))
    }
}
