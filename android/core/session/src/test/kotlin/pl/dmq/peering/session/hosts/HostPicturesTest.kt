package pl.dmq.peering.session.hosts

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.agent.MemoryStore

class HostPicturesTest {
    private val store = MemoryStore()

    @Test
    fun theModelAndThePickSurviveARelaunch() {
        val pictures = HostPictures(store)
        pictures.remember("a", "Mac mini (M2, 2023)", isWindows = false)
        pictures.pick("a", ComputerFrame.IMac)
        pictures.remember("b", null, isWindows = true)

        val relaunched = HostPictures(store).known.value
        assertEquals(ComputerFrame.IMac, relaunched["a"]?.shown)
        assertEquals(ComputerFrame.MacMini, relaunched["a"]?.automatic)
        assertEquals(ComputerFrame.WindowsPc, relaunched["b"]?.shown)
    }

    @Test
    fun aHostThatStopsNamingItsModelKeepsTheLastOne() {
        val pictures = HostPictures(store)
        for (model in listOf("iMac19,1", null, "  ")) pictures.remember("a", model, isWindows = false)

        assertEquals("iMac19,1", pictures.known.value["a"]?.model)
    }

    @Test
    fun goingBackToAutomaticKeepsTheModel() {
        val pictures = HostPictures(store)
        pictures.remember("a", "iMac19,1", isWindows = false)
        pictures.pick("a", ComputerFrame.MacMini)
        pictures.pick("a", null)

        val relaunched = HostPictures(store).known.value.getValue("a")
        assertNull(relaunched.picked)
        assertEquals(ComputerFrame.IMac, relaunched.shown)
    }

    @Test
    fun anEndlessModelIsCutShort() {
        val pictures = HostPictures(store)
        pictures.remember("a", "x".repeat(5000), isWindows = false)

        assertEquals(80, pictures.known.value["a"]?.model?.length)
    }

    /** A picture only a later version draws must not cost the other computers theirs. */
    @Test
    fun aPickFromALaterVersionFallsBackToTheModel() {
        store.write("host-pictures", """{"a":{"model":"iMac19,1","pick":"Hologram"},"b":{"pick":"MacMini"}}""")

        val known = HostPictures(store).known.value
        assertEquals(ComputerFrame.IMac, known["a"]?.shown)
        assertEquals(ComputerFrame.MacMini, known["b"]?.shown)
    }
}
