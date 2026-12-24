package pl.dmq.peering.feature.share

import org.junit.Assert.assertEquals
import org.junit.Test

class SendProgressTest {
    @Test
    fun nothingWaitingMeansNoScreen() {
        assertEquals(SendStage.NONE, SendStage.of(waiting = 0, computerReady = true, canBrowseFiles = true))
    }

    @Test
    fun filesWaitForAComputerThatIsNotReady() {
        assertEquals(SendStage.WAITING_FOR_COMPUTER, SendStage.of(waiting = 2, computerReady = false, canBrowseFiles = true))
    }

    @Test
    fun aComputerWithoutFileBrowsingCannotSayWhereTheyGo() {
        assertEquals(SendStage.WAITING_FOR_COMPUTER, SendStage.of(waiting = 2, computerReady = true, canBrowseFiles = false))
    }

    @Test
    fun aReadyComputerWithFilesAsksForAFolder() {
        assertEquals(SendStage.CHOOSING, SendStage.of(waiting = 2, computerReady = true, canBrowseFiles = true))
    }

    @Test
    fun theButtonWaitsForAFolderThenSendsThenReportsDone() {
        assertEquals(SendAction.UNAVAILABLE, SendAction.of(started = false, uploading = false, hasFolder = false))
        assertEquals(SendAction.SEND, SendAction.of(started = false, uploading = false, hasFolder = true))
        assertEquals(SendAction.SENDING, SendAction.of(started = true, uploading = true, hasFolder = true))
        assertEquals(SendAction.DONE, SendAction.of(started = true, uploading = false, hasFolder = true))
        assertEquals(listOf(SendAction.SEND, SendAction.DONE), SendAction.entries.filter { it.isAvailable })
    }

    @Test
    fun anUploadRunningBeforeSendWasTappedDoesNotCountAsSending() {
        assertEquals(SendAction.SEND, SendAction.of(started = false, uploading = true, hasFolder = true))
    }
}
