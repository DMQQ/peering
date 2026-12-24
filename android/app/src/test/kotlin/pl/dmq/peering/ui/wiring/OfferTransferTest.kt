package pl.dmq.peering.ui.wiring

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.files.DownloadFailure
import pl.dmq.peering.session.files.FileTransfer

class OfferTransferTest {
    private val before = FileTransfer.Finished("/old")

    @Test
    fun aFinishedTransferOfAnotherPathIsNotTheEndOfTheFetch() {
        assertFalse(OfferTransfer.ends(FileTransfer.Finished("/files/other"), before, "/offered"))
    }

    @Test
    fun aFailedTransferOfAnotherPathIsNotTheEndOfTheFetch() {
        assertFalse(OfferTransfer.ends(FileTransfer.Failed("/files/other", DownloadFailure.Corrupt), before, "/offered"))
    }

    @Test
    fun theOfferedPathFinishingOrFailingEndsTheFetch() {
        assertTrue(OfferTransfer.ends(FileTransfer.Finished("/offered"), before, "/offered"))
        assertTrue(OfferTransfer.ends(FileTransfer.Failed("/offered", DownloadFailure.Corrupt), before, "/offered"))
    }

    @Test
    fun theTransferShownBeforeTheFetchIsNeverItsEnd() {
        assertFalse(OfferTransfer.ends(before, before, "/old"))
    }

    @Test
    fun aCancelledFetchEndsRatherThanWaitingForEver() {
        assertTrue(OfferTransfer.ends(FileTransfer.Idle, FileTransfer.Idle, "/offered"))
    }
}
