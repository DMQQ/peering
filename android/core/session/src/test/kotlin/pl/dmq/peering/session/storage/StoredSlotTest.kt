package pl.dmq.peering.session.storage

import kotlinx.serialization.Serializable
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.agent.MemoryStore
import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.session.ports.StoredRead
import pl.dmq.peering.session.testing.FakeSecretStore

class StoredSlotTest {
    @Serializable
    private data class Note(val words: List<String>, val pinned: Boolean = false)

    private val settings = MemoryStore()
    private val setting = StoredSlot(settings, KEY, Note.serializer())
    private val secrets = FakeSecretStore()
    private val sealed = StoredSlot(secrets, KEY, Note.serializer())
    private val strict = StoredSlot(secrets, KEY, Note.serializer(), whenDamaged = DamagedValue.REFUSE)

    private fun seal(text: String) = secrets.put(KEY, text.encodeToByteArray())

    @Test
    fun nothingStoredAndEmptyTextLoadAsNothing() {
        assertEquals(StoredSlot.Loaded.Nothing, setting.load())
        settings.write(KEY, "")
        assertEquals(StoredSlot.Loaded.Nothing, setting.load())
    }

    @Test
    fun aSavedValueLoadsBackAsThePlainJsonAnOlderBuildReads() {
        assertTrue(setting.save(Note(listOf("one"), pinned = true)))
        assertEquals("""{"words":["one"],"pinned":true}""", settings.read(KEY))
        assertEquals(StoredSlot.Loaded.Value(Note(listOf("one"), pinned = true)), setting.load())
    }

    @Test
    fun aValueFromAnOlderShapeStillLoads() {
        settings.write(KEY, """{"words":["one"]}""")
        assertEquals(StoredSlot.Loaded.Value(Note(listOf("one"))), setting.load())
    }

    @Test
    fun halfWrittenTextAndAnotherShapeAreUnreadableAndLoadingThemWritesNothing() {
        for (text in listOf(HALF_WRITTEN, NEWER_SHAPE)) {
            settings.write(KEY, text)
            assertEquals(StoredSlot.Loaded.Unreadable(permanent = true), setting.load())
            assertEquals(mapOf(KEY to text), settings.values)
        }
    }

    @Test
    fun aSaveOverUnreadableTextKeepsItUnderTheSideKey() {
        settings.write(KEY, HALF_WRITTEN)
        assertTrue(setting.save(Note(listOf("new"))))
        assertEquals(HALF_WRITTEN, settings.read(SIDE_KEY))
        assertEquals(StoredSlot.Loaded.Value(Note(listOf("new"))), setting.load())
    }

    @Test
    fun anUpdateStartsFromTheFallbackOnlyWhenNothingReadableIsStored() {
        settings.write(KEY, NEWER_SHAPE)
        assertEquals(Note(listOf("new")), setting.update(Note(emptyList())) { it.copy(words = it.words + "new") })
        assertEquals(NEWER_SHAPE, settings.read(SIDE_KEY))
        assertEquals(Note(listOf("new", "two")), setting.update(Note(listOf("fallback"))) { it.copy(words = it.words + "two") })
    }

    @Test
    fun theNewestUnreadableTextReplacesTheOlderSideCopyAndReadableTextNever() {
        settings.write(KEY, HALF_WRITTEN)
        setting.save(Note(listOf("first")))
        settings.write(KEY, NEWER_SHAPE)
        setting.save(Note(listOf("second")))
        setting.save(Note(listOf("third")))
        assertEquals(NEWER_SHAPE, settings.read(SIDE_KEY))
    }

    @Test
    fun aFailureThatMayPassRefusesEveryWriteAndTheValueReturns() {
        sealed.save(Note(listOf("kept")))
        val reopened = StoredSlot(secrets, KEY, Note.serializer())
        secrets.unreadable = StoredRead.Unreadable(permanent = false)

        assertFalse(reopened.save(Note(listOf("new"))))
        assertNull(reopened.update(Note(emptyList())) { it.copy(words = it.words + "new") })

        secrets.unreadable = null
        assertEquals(StoredSlot.Loaded.Value(Note(listOf("kept"))), reopened.load())
    }

    @Test
    fun aDamagedSealedValueIsKeptAsideBeforeTheFirstWriteOverIt() {
        seal(HALF_WRITTEN)
        assertTrue(sealed.save(Note(listOf("new"))))
        assertEquals(HALF_WRITTEN, secrets.stored(SIDE_KEY))
        assertEquals("""{"words":["new"]}""", secrets.stored(KEY))
    }

    @Test
    fun aDamagedValueThatCannotBeKeptAsideIsNotOverwritten() {
        seal(HALF_WRITTEN)
        val stuck = object : SecretStore by secrets {
            override fun keepAside(key: String) = false
        }
        assertFalse(StoredSlot(stuck, KEY, Note.serializer()).save(Note(listOf("new"))))
        assertEquals(HALF_WRITTEN, secrets.stored(KEY))
    }

    @Test
    fun aSlotThatNeverReplacesRefusesDamagedBytesToo() {
        seal(HALF_WRITTEN)
        assertFalse(strict.save(Note(listOf("new"))))
        assertEquals(HALF_WRITTEN, secrets.stored(KEY))
        assertNull(secrets.stored(SIDE_KEY))
    }

    @Test
    fun aWriteThatDoesNotPersistLeavesTheOldValueInForce() {
        sealed.save(Note(listOf("old")))
        secrets.writesSucceed = false
        assertFalse(sealed.save(Note(listOf("new"))))
        assertEquals(StoredSlot.Loaded.Value(Note(listOf("old"))), sealed.load())
    }

    private companion object {
        const val KEY = "probe"
        const val SIDE_KEY = "probe.unreadable"
        const val HALF_WRITTEN = """{"words":["one","tw"""
        const val NEWER_SHAPE = """{"words":{"first":"one"}}"""
    }
}
