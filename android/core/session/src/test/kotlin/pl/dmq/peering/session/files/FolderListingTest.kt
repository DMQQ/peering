package pl.dmq.peering.session.files

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.TerminalEvent
import kotlin.time.Duration.Companion.seconds

/** A folder the computer never answers about: nothing resends a request lost with its connection. */
@OptIn(ExperimentalCoroutinesApi::class)
class FolderListingTest {
    private val id = "3F2504E0-4F89-41D3-9A0C-0305E82C3301"

    private fun TestScope.browser() = FileBrowser(
        browserID = id, send = {}, writeDownloadRange = { _, _ -> }, scope = backgroundScope, listingPatience = 20.seconds,
    )

    private fun listing(path: String) = TerminalEvent.Directory(id, path, emptyList(), truncated = false)

    private fun TestScope.pass(seconds: Int) {
        advanceTimeBy(seconds.seconds)
        runCurrent()
    }

    @Test
    fun aFolderNeverAnsweredIsGivenUpOnAfterTwentySeconds() = runTest {
        val browser = browser()
        browser.open("/work")
        pass(19)
        assertTrue(browser.state.value.listingLoading)
        pass(1)
        assertFalse(browser.state.value.listingLoading)
        assertTrue(browser.state.value.isListingUnanswered)
        assertEquals("/work", browser.state.value.askedPath)
    }

    @Test
    fun anAnswerInTimeStands() = runTest {
        val browser = browser()
        browser.open("/work")
        pass(19)
        browser.onEvent(listing("/work"))
        pass(30)
        assertEquals("/work", browser.state.value.listing?.path)
        assertNull(browser.state.value.browseFailure)
    }

    /** The first folder's time must not cut the second one short. */
    @Test
    fun eachFolderAskedForGetsItsOwnTwentySeconds() = runTest {
        val browser = browser()
        browser.open("/work")
        pass(15)
        browser.list("/play")
        pass(15)
        assertTrue(browser.state.value.listingLoading)
        pass(5)
        assertTrue(browser.state.value.isListingUnanswered)
        assertEquals("/play", browser.state.value.askedPath)
    }

    @Test
    fun anAnswerThatComesLateStillOpensTheFolder() = runTest {
        val browser = browser()
        browser.open("/work")
        pass(20)
        browser.onEvent(listing("/work"))
        assertEquals("/work", browser.state.value.listing?.path)
        assertFalse(browser.state.value.isListingUnanswered)
    }

    @Test
    fun askingAgainClearsTheFailureAndWaitsAgain() = runTest {
        val browser = browser()
        browser.open("/work")
        pass(20)
        browser.list("/work")
        assertTrue(browser.state.value.listingLoading)
        assertNull(browser.state.value.browseFailure)
        pass(20)
        assertTrue(browser.state.value.isListingUnanswered)
    }

    @Test
    fun theFoldersReadAreRemembered() = runTest {
        val browser = browser()
        browser.onEvent(listing("/Users/me"))
        browser.onEvent(listing("/Users/me/Desktop"))
        assertEquals(setOf("/Users/me", "/Users/me/Desktop"), browser.state.value.foldersRead)
    }
}
