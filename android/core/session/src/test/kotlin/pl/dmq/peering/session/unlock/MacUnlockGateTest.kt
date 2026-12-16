package pl.dmq.peering.session.unlock

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.NoticePayload

private val locked = NoticePayload(message = "This Mac is locked.", symbol = "lock.fill", lockedDisplayID = 1, code = "screen-locked")
private val asleep = NoticePayload(message = "This Mac's screen is asleep.", code = "screen-asleep")
private val prompt = NoticePayload(message = "asking", code = "prompt-outside-picture", promptDisplayID = 1)

class MacUnlockGateTest {
    private fun observing(notices: List<NoticePayload?>): List<Boolean> {
        val gate = MacUnlockGate()
        return notices.map(gate::observe)
    }

    @Test
    fun gateShowsOncePerLock() {
        assertEquals(listOf(true, false, false, true), observing(listOf(locked, locked, null, locked)))
    }

    @Test
    fun gateIgnoresOtherNotices() {
        assertEquals(listOf(false, false), observing(listOf(asleep, null)))
    }

    @Test
    fun gateTreatsALockedDisplayFromAnOlderHostAsLocked() {
        assertEquals(listOf(true), observing(listOf(NoticePayload(message = null, lockedDisplayID = 3))))
    }

    @Test
    fun requestReopensOnlyWhileLocked() {
        val gate = MacUnlockGate()
        val shown = gate.observe(locked)

        assertTrue(shown)
        assertEquals(listOf(true, false, false), listOf(gate.request(locked), gate.request(null), gate.request(asleep)))
    }

    @Test
    fun aPromptOutsideThePictureIsAskingForAPasswordButIsNotALock() {
        assertTrue(MacUnlockGate.isAskingForPassword(prompt))
        assertFalse(MacUnlockGate.isLocked(prompt))
        assertFalse(MacUnlockGate.isAskingForPassword(null))
    }

    @Test
    fun aPasswordWindowOpensTheSheetOncePerPrompt() {
        val gate = MacUnlockGate()

        val answers = listOf(prompt, prompt, null, prompt).map(gate::observePrompt)

        assertEquals(listOf(true, false, false, true), answers)
    }
}

class MacUnlockCoordinatorTest {
    private val coordinator = MacUnlockCoordinator()

    @Test
    fun aLockOpensTheUnlockSheetOnceAndItsEndClosesIt() {
        coordinator.observe(locked, "mac")
        assertEquals(MacUnlockCoordinator.Presented("mac", MacPasswordPurpose.Unlock), coordinator.presented.value)

        coordinator.dismiss()
        coordinator.observe(locked, "mac")
        assertNull(coordinator.presented.value)

        coordinator.show("mac")
        coordinator.observe(null, "mac")
        assertNull(coordinator.presented.value)
    }

    @Test
    fun aPromptOpensTheAuthorizeSheetAndAnsweringItClosesIt() {
        coordinator.observe(prompt, "mac")
        assertEquals(MacPasswordPurpose.Authorize, coordinator.presented.value?.purpose)

        coordinator.observe(null, "mac")
        assertNull(coordinator.presented.value)
    }

    @Test
    fun anAuthorizeSheetStaysWhileThePromptStands() {
        coordinator.showAuthorization("mac")

        coordinator.observe(prompt, "mac")

        assertEquals(MacPasswordPurpose.Authorize, coordinator.presented.value?.purpose)
    }

    @Test
    fun anotherComputersNoticeDoesNotCloseThisSheet() {
        coordinator.observe(locked, "one")

        coordinator.observe(null, "two")

        assertEquals("one", coordinator.presented.value?.hostId)
    }

    @Test
    fun eachComputerHasItsOwnLock() {
        coordinator.observe(locked, "one")
        coordinator.dismiss()

        coordinator.observe(locked, "two")

        assertEquals("two", coordinator.presented.value?.hostId)
    }

    @Test
    fun anExplicitRequestOpensAClosedSheetOnlyWhileLocked() {
        coordinator.observe(locked, "mac")
        coordinator.dismiss()
        coordinator.request("mac")

        coordinator.observe(locked, "mac")

        assertEquals(MacPasswordPurpose.Unlock, coordinator.presented.value?.purpose)
    }
}
