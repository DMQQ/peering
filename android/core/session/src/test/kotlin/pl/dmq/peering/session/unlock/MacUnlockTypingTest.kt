package pl.dmq.peering.session.unlock

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.wire.KeyDown
import pl.dmq.peering.wire.KeyUp
import pl.dmq.peering.wire.Modifiers
import pl.dmq.peering.wire.RemoteCommand
import pl.dmq.peering.wire.TextInput

private val none = Modifiers(0L)
private val shift = Modifiers(Modifiers.SHIFT)

class MacUnlockKeystrokesTest {
    @Test
    fun typingUsesKeysWhereMappedAndEndsWithReturn() {
        val commands = MacUnlockKeystrokes.typing("aB€") { codepoint ->
            when (codepoint.toChar()) {
                'a' -> MacKey(0, needsShift = false)
                'B' -> MacKey(11, needsShift = true)
                else -> null
            }
        }

        assertEquals(
            listOf(
                KeyDown(0, none), KeyUp(0, none),
                KeyDown(11, shift), KeyUp(11, shift),
                TextInput("€"),
                KeyDown(36, none), KeyUp(36, none),
            ),
            commands,
        )
    }

    @Test
    fun theUsLayoutMapsLettersDigitsAndShiftedSymbols() {
        assertEquals(MacKey(0, false), UsKeys.of('a'.code))
        assertEquals(MacKey(0, true), UsKeys.of('A'.code))
        assertEquals(MacKey(18, true), UsKeys.of('!'.code))
        assertEquals(MacKey(27, false), UsKeys.of('-'.code))
        assertEquals(MacKey(27, true), UsKeys.of('_'.code))
        assertEquals(MacKey(49, false), UsKeys.of(' '.code))
    }

    @Test
    fun aCharacterOutsideTheTableTravelsAsText() {
        assertNull(UsKeys.of('é'.code))
        assertNull(UsKeys.of(0x1F512))
        assertEquals(TextInput("🔒"), MacUnlockKeystrokes.typing("🔒").first())
    }

    @Test
    fun wakeIsShiftPressedAndReleasedAlone() {
        assertEquals(listOf<RemoteCommand>(KeyDown(56, none), KeyUp(56, none)), MacUnlockKeystrokes.wake)
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
class MacPasswordTyperTest {
    private val sent = mutableListOf<RemoteCommand>()
    private val pauses = mutableListOf<Long>()
    private val typer = MacPasswordTyper(send = { sent += it }, pause = { pauses += it; sent += TextInput("|pause|") })

    @Test
    fun unlockShowsTheLockScreenThenWakesWaitsAndTypes() = runTest {
        var shown = false

        typer.unlock("a") { shown = true; sent += TextInput("|shown|") }

        assertTrue(shown)
        assertEquals(listOf(MacPasswordTyper.WAKE_MILLIS), pauses)
        assertEquals(
            listOf<RemoteCommand>(
                TextInput("|shown|"), KeyDown(56, none), KeyUp(56, none), TextInput("|pause|"),
                KeyDown(0, none), KeyUp(0, none), KeyDown(36, none), KeyUp(36, none),
            ),
            sent,
        )
    }

    @Test
    fun authorizeTypesAtOnceWithoutWakingOrWaiting() {
        typer.authorize("a")

        assertEquals(listOf<RemoteCommand>(KeyDown(0, none), KeyUp(0, none), KeyDown(36, none), KeyUp(36, none)), sent)
        assertTrue(pauses.isEmpty())
    }
}

class MacPasswordStoreTest {
    private class Memory : SecretStore {
        val items = mutableMapOf<String, ByteArray>()

        override fun get(key: String): ByteArray? = items[key]

        override fun put(key: String, value: ByteArray): Boolean = true.also { items[key] = value }

        override fun remove(key: String): Boolean = true.also { items.remove(key) }
    }

    @Test
    fun storeKeepsOnePasswordPerComputer() {
        val store = MacPasswordStore(Memory())
        store.save("one", "A")
        store.save("two", "B")

        assertEquals("one", store.password("A"))
        assertTrue(store.hasPassword("B"))
        store.forget("A")
        assertFalse(store.hasPassword("A"))
        assertNull(store.password("A"))
        assertEquals("two", store.password("B"))
    }

    @Test
    fun theHostIdIsNeverAFileNameInTheStore() {
        val memory = Memory()

        MacPasswordStore(memory).save("secret", "../x/y")

        assertTrue(memory.items.keys.single().all { it.isLetterOrDigit() || it == '.' || it == '-' })
    }
}

class MacUnlockCopyTest {
    @Test
    fun primaryAsksForThePasswordUntilOneIsSavedAndCanBeConfirmed() {
        assertEquals(MacUnlockPrimary.EnterPassword, MacUnlockCopy.primary(hasSavedPassword = false, deviceUnlockAvailable = true))
        assertEquals(MacUnlockPrimary.UseSavedPassword, MacUnlockCopy.primary(hasSavedPassword = true, deviceUnlockAvailable = true))
        assertEquals(MacUnlockPrimary.EnterPassword, MacUnlockCopy.primary(hasSavedPassword = true, deviceUnlockAvailable = false))
    }
}
