package pl.dmq.peering.feature.remote.unlock

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.session.unlock.MacPasswordPurpose
import pl.dmq.peering.session.unlock.MacPasswordStore
import pl.dmq.peering.session.unlock.MacUnlockPrimary

@OptIn(ExperimentalCoroutinesApi::class)
class MacUnlockModelTest {
    private class Memory(var accepts: Boolean = true) : SecretStore {
        val items = mutableMapOf<String, ByteArray>()

        override fun get(key: String): ByteArray? = items[key]

        override fun put(key: String, value: ByteArray): Boolean = accepts.also { if (it) items[key] = value }

        override fun remove(key: String): Boolean = true.also { items.remove(key) }
    }

    private val secrets = Memory()
    private val typed = mutableListOf<String>()
    private var deviceAnswers = true
    private var unsavable = 0

    private fun TestScope.model(purpose: MacPasswordPurpose = MacPasswordPurpose.Unlock, deviceUnlock: Boolean = true) = MacUnlockModel(
        purpose = purpose,
        hostId = "mac",
        passwords = MacPasswordStore(secrets),
        device = { deviceAnswers },
        deviceUnlockAvailable = deviceUnlock,
        scope = this,
        storage = StandardTestDispatcher(testScheduler),
        typePassword = { typed += it },
        savedPasswordFailed = { unsavable++ },
        waitForTheComputer = {},
    )

    @Test
    fun withNothingSavedTheMainButtonOpensTheField() = runTest {
        val model = model().also { it.load() }
        advanceUntilIdle()

        assertEquals(MacUnlockPrimary.EnterPassword, model.state.value.primary)
        model.primaryAction()
        assertTrue(model.state.value.isEnteringPassword)
        assertFalse(model.state.value.canSubmit)
    }

    @Test
    fun aTypedPasswordIsSavedWhenRememberedAndTyped() = runTest {
        val model = model()
        model.startEntering()
        model.onPasswordChange("hunter2")

        model.primaryAction()
        advanceUntilIdle()

        assertEquals(listOf("hunter2"), typed)
        assertEquals(1, secrets.items.size)
    }

    @Test
    fun aPasswordNotToBeRememberedIsTypedAndNeverKept() = runTest {
        val model = model()
        model.startEntering()
        model.onPasswordChange("hunter2")
        model.onRememberChange(false)

        model.submitTyped()
        advanceUntilIdle()

        assertEquals(listOf("hunter2"), typed)
        assertTrue(secrets.items.isEmpty())
    }

    @Test
    fun aPasswordThatCannotBeKeptIsStillTypedOnce() = runTest {
        secrets.accepts = false
        val model = model()
        model.startEntering()
        model.onPasswordChange("hunter2")

        model.submitTyped()
        advanceUntilIdle()

        assertEquals(listOf("hunter2"), typed)
        assertEquals(1, unsavable)
    }

    @Test
    fun aSavedPasswordIsReleasedOnlyAfterTheDeviceUnlock() = runTest {
        MacPasswordStore(secrets).save("saved", "mac")
        val model = model().also { it.load() }
        advanceUntilIdle()
        assertEquals(MacUnlockPrimary.UseSavedPassword, model.state.value.primary)

        deviceAnswers = false
        model.primaryAction()
        advanceUntilIdle()
        assertTrue(typed.isEmpty())
        assertEquals(UnlockFailure.DeviceUnlockFailed, model.state.value.failure)

        deviceAnswers = true
        model.primaryAction()
        advanceUntilIdle()
        assertEquals(listOf("saved"), typed)
    }

    @Test
    fun withoutADeviceUnlockASavedPasswordIsNeverReleased() = runTest {
        MacPasswordStore(secrets).save("saved", "mac")
        val model = model(deviceUnlock = false).also { it.load() }
        advanceUntilIdle()

        assertEquals(MacUnlockPrimary.EnterPassword, model.state.value.primary)
    }

    @Test
    fun aComputerStillLockedAfterTheWaitAsksForTheFieldAgain() = runTest {
        val model = model()
        model.startEntering()
        model.onPasswordChange("wrong")

        model.submitTyped()
        advanceUntilIdle()

        val ui = model.state.value
        assertFalse(ui.isWorking)
        assertEquals("", ui.password)
        assertEquals(UnlockFailure.StillLocked, ui.failure)
        assertTrue(ui.isEnteringPassword)
    }

    @Test
    fun aPromptStillAskingSaysSo() = runTest {
        val model = model(MacPasswordPurpose.Authorize)
        model.startEntering()
        model.onPasswordChange("wrong")

        model.submitTyped()
        advanceUntilIdle()

        assertEquals(UnlockFailure.StillAsking, model.state.value.failure)
    }
}
