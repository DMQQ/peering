package pl.dmq.peering.session.clipboard

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.agent.MemoryStore
import pl.dmq.peering.session.clipboard.ClipboardDirection.FROM_COMPUTER
import pl.dmq.peering.session.clipboard.ClipboardDirection.TO_COMPUTER
import pl.dmq.peering.session.ports.StoredRead
import pl.dmq.peering.session.testing.FakeSecretStore
import pl.dmq.peering.wire.MAX_CLIPBOARD_IMAGE_BYTES

class ClipboardHistoryTest {
    private var now = 1_000L
    private val secrets = FakeSecretStore()
    private val settings = MemoryStore()
    private val store = ClipboardHistoryStore(secrets, settings)

    private fun history(limit: Int = 25, imageBudget: Int = 1_000, kept: ClipboardHistoryStore? = null) =
        ClipboardHistory(kept, { now }, limit, imageBudget)

    private fun ClipboardHistory.texts() = entries.value.map { (it.content as ClipboardContent.Text).text }

    private fun text(value: String) = ClipboardContent.Text(value)

    private fun image(size: Int, fill: Byte = 1) = ClipboardContent.Image(ByteArray(size) { fill })

    @Test
    fun newestComesFirst() {
        val history = history()
        history.record(text("a"), FROM_COMPUTER)
        history.record(text("b"), TO_COMPUTER)

        assertEquals(listOf("b", "a"), history.texts())
    }

    @Test
    fun theLimitDropsTheOldest() {
        val history = history(limit = 3)
        listOf("a", "b", "c", "d").forEach { history.record(text(it), FROM_COMPUTER) }

        assertEquals(listOf("d", "c", "b"), history.texts())
    }

    @Test
    fun aRepeatMovesToTheTopWithTheNewTimeAndDirection() {
        val history = history()
        history.record(text("a"), FROM_COMPUTER)
        history.record(text("b"), FROM_COMPUTER)
        now = 2_000L
        history.record(text("a"), TO_COMPUTER)

        val top = history.entries.value.first()
        assertEquals(listOf("a", "b"), history.texts())
        assertEquals(2_000L, top.atMillis)
        assertEquals(TO_COMPUTER, top.direction)
    }

    @Test
    fun theSamePictureIsKeptOnce() {
        val history = history()
        history.record(image(10), FROM_COMPUTER)
        history.record(image(10), TO_COMPUTER)
        history.record(image(10, fill = 2), TO_COMPUTER)

        assertEquals(2, history.entries.value.size)
    }

    @Test
    fun blankTextAndOversizedTextAreNotKept() {
        val history = history()
        history.record(text(" \n"), FROM_COMPUTER)
        history.record(text("a".repeat(ClipboardHistory.MAX_TEXT_BYTES + 1)), FROM_COMPUTER)
        history.record(text("a".repeat(ClipboardHistory.MAX_TEXT_BYTES)), FROM_COMPUTER)

        assertEquals(1, history.entries.value.size)
    }

    @Test
    fun aPictureOverTheSizeCapOrEmptyIsNotKept() {
        val history = history(imageBudget = Int.MAX_VALUE)
        history.record(image(MAX_CLIPBOARD_IMAGE_BYTES + 1), FROM_COMPUTER)
        history.record(image(0), FROM_COMPUTER)
        history.record(image(MAX_CLIPBOARD_IMAGE_BYTES), FROM_COMPUTER)

        assertEquals(1, history.entries.value.size)
    }

    @Test
    fun picturesBeyondTheBudgetDropOldestFirstAndNeverTheNewest() {
        val history = history(imageBudget = 100)
        history.record(image(60, 1), FROM_COMPUTER)
        history.record(text("t"), FROM_COMPUTER)
        history.record(image(60, 2), FROM_COMPUTER)

        val kept = history.entries.value.map { it.content }
        assertEquals(listOf(image(60, 2), text("t")), kept)
    }

    @Test
    fun removeAndClearForgetEntries() {
        val history = history()
        history.record(text("a"), FROM_COMPUTER)
        history.record(text("b"), FROM_COMPUTER)
        history.remove(history.entries.value.first().id)
        assertEquals(listOf("a"), history.texts())

        history.clear()
        assertTrue(history.entries.value.isEmpty())
    }

    @Test
    fun textSurvivesARelaunchAndPicturesDoNot() {
        val first = history(kept = store)
        first.record(text("a"), FROM_COMPUTER)
        first.record(image(10), FROM_COMPUTER)
        first.record(text("b"), TO_COMPUTER)

        val second = history(kept = store).apply { open() }

        assertEquals(listOf("b", "a"), second.texts())
        assertEquals(TO_COMPUTER, second.entries.value.first().direction)
    }

    @Test
    fun clearingIsPersisted() {
        val first = history(kept = store)
        first.record(text("a"), FROM_COMPUTER)
        first.clear()

        assertTrue(history(kept = store).apply { open() }.entries.value.isEmpty())
    }

    @Test
    fun aDamagedStoreStartsOverAndLeavesNoCopyOfWhatMayHoldAPassword() {
        secrets.put(KEY, "{nope".encodeToByteArray())
        val history = history(kept = store)
        history.record(text("a"), FROM_COMPUTER)

        assertEquals(listOf("a"), history(kept = store).apply { open() }.texts())
        assertNull(secrets.stored("$KEY.unreadable"))
    }

    @Test
    fun aStoreThatCannotBeReadForNowIsNotSavedOverAndItsTextsReturn() {
        history(kept = store).record(text("kept"), FROM_COMPUTER)
        secrets.unreadable = StoredRead.Unreadable(permanent = false)
        val history = history(kept = ClipboardHistoryStore(secrets, settings))
        history.record(text("copied meanwhile"), FROM_COMPUTER)
        assertEquals(listOf("copied meanwhile"), history.texts())

        secrets.unreadable = null
        history.open()
        assertEquals(listOf("copied meanwhile", "kept"), history.texts())
        assertEquals(listOf("copied meanwhile", "kept"), ClipboardHistoryStore(secrets, settings).load()!!.map { it.text })
    }

    @Test
    fun anOlderBuildsHistoryMovesOutOfTheSettings() {
        settings.write("clipboard_history", OLD)
        val history = history(kept = store).apply { open() }

        assertEquals(listOf("old"), history.texts())
        assertEquals(700L, history.entries.value.single().atMillis)
        assertEquals("", settings.read("clipboard_history"))
        assertEquals(listOf("old"), history(kept = store).apply { open() }.texts())
    }

    @Test
    fun theOldCopyStaysWhenTheSealedStoreTakesNothing() {
        settings.write("clipboard_history", OLD)
        secrets.writesSucceed = false
        history(kept = store).open()
        assertEquals(OLD, settings.read("clipboard_history"))
    }

    @Test
    fun aSecretIsShownAsOneAndNeverKeptEvenWhenItComesBackUnmarked() {
        val history = history(kept = store)
        history.record(text("hunter2"), FROM_COMPUTER)
        history.record(text("hello"), FROM_COMPUTER)

        assertTrue(history.received(text("hunter2").concealed()).isConcealed)
        history.record(text("hunter2"), TO_COMPUTER)
        assertTrue(history.received(text("hunter2")).isConcealed)
        assertFalse(history.received(text("hello")).isConcealed)

        assertEquals(listOf("hello"), history.texts())
        assertFalse("hunter2" in secrets.stored(KEY)!!)
    }

    @Test
    fun aSecretPictureIsNotKept() {
        val history = history()
        assertTrue(history.received(image(10).concealed()).isConcealed)
        history.record(image(10), TO_COMPUTER)
        assertTrue(history.entries.value.isEmpty())
    }

    @Test
    fun anEmptySecretDoesNotHideAnEmptyClipboard() {
        val history = history()
        history.received(text("").concealed())
        assertFalse(history.received(text("")).isConcealed)
    }

    private companion object {
        const val KEY = "clipboard-history"
        const val OLD = """[{"text":"old","at":700,"direction":"FROM_COMPUTER"}]"""
    }
}
