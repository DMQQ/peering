package pl.dmq.peering.session.files

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.ports.KeyValueStore

class HomeFolderTest {
    private val floor = "/Users/me"

    @Test
    fun userHomeIsTheFolderUnderUsersAndNothingElsewhere() {
        assertEquals("/Users/me", HomeFolder.userHome("/Users/me/Work/a"))
        assertNull(HomeFolder.userHome("/Users"))
        assertNull(HomeFolder.userHome("/tmp/x/y"))
    }

    @Test
    fun theFloorOffersNothingAbove() {
        assertNull(HomeFolder.parent(floor, floor))
        assertEquals(floor, HomeFolder.parent("$floor/Work", floor))
        assertEquals("/", HomeFolder.parent("/tmp", null))
    }

    @Test
    fun theFloorReadsAsHome() {
        assertEquals("Home", HomeFolder.title(floor, floor, "Home"))
        assertEquals("Work", HomeFolder.title("$floor/Work", floor, "Home"))
        assertEquals("/", HomeFolder.title("/", null, "Home"))
    }

    @Test
    fun theTrailNamesThreeFoldersAboveNearestLast() {
        assertEquals("b › c › d", HomeFolder.trail("$floor/a/b/c/d/e", floor, "Home"))
        assertEquals("Home › a", HomeFolder.trail("$floor/a/b", floor, "Home"))
        assertNull(HomeFolder.trail(floor, floor, "Home"))
    }

    @Test
    fun ancestorsRunNearestFirstDownToTheFloor() {
        assertEquals(listOf("$floor/a", floor), HomeFolder.ancestors("$floor/a/b", floor))
    }

    @Test
    fun theLastFolderIsKeptPerComputerUntilForgotten() {
        val values = mutableMapOf<String, String>()
        val memory = FolderMemory(object : KeyValueStore {
            override fun read(key: String) = values[key]

            override fun write(key: String, value: String) {
                values[key] = value
            }
        })
        memory.remember("$floor/Work", "mac-studio")
        memory.remember("relative", "mac-studio")
        assertEquals("$floor/Work", memory.folder("mac-studio"))
        assertNull(memory.folder("mac-laptop"))
        memory.forget("mac-studio")
        assertNull(memory.folder("mac-studio"))
    }
}
