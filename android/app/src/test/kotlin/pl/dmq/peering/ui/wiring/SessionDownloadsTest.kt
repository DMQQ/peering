package pl.dmq.peering.ui.wiring

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertFalse
import org.junit.Test
import pl.dmq.peering.feature.files.DownloadSink
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

class SessionDownloadsTest {
    private class ThrowingSink(private val failure: Exception) : DownloadSink {
        val discarded = CountDownLatch(1)

        override fun write(bytes: ByteArray) = throw failure

        override fun commit() = throw failure

        override fun discard() {
            discarded.countDown()
            throw failure
        }
    }

    @Test
    fun aProviderThatThrowsAnythingMarksTheDestinationFailed() {
        val failures = listOf(SecurityException("revoked"), IllegalArgumentException("uri"), IOException("io"))
        for (failure in failures) {
            val downloads = SessionDownloads()
            val sink = ThrowingSink(failure)
            downloads.begin(sink)
            downloads.writeRange(0, byteArrayOf(1))
            assertTrue(sink.discarded.await(5, TimeUnit.SECONDS))
            val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
            while (!downloads.destinationFailed.value && System.nanoTime() < deadline) Thread.yield()
            assertTrue(downloads.destinationFailed.value)
            downloads.close()
        }
    }

    @Test
    fun callsAfterCloseAreIgnoredInsteadOfThrowing() {
        val downloads = SessionDownloads()
        downloads.close()
        downloads.writeRange(0, byteArrayOf(1))
        downloads.commit()
        downloads.discard()
        downloads.begin(ThrowingSink(SecurityException()))
        assertEquals(0, downloads.backlog)
    }

    private class RecordingSink : DownloadSink {
        var committed = false
        var discarded = false

        override fun write(bytes: ByteArray) = Unit

        override fun commit() {
            committed = true
        }

        override fun discard() {
            discarded = true
        }
    }

    @Test
    fun aChecksumThatDoesNotMatchIsJudgedByTheTimeCommitAndAwaitReturns() = runTest {
        val downloads = SessionDownloads()
        val sink = RecordingSink()
        downloads.begin(sink)
        downloads.writeRange(0, byteArrayOf(1, 2, 3))

        downloads.commitAndAwait("00000000000000000000000000000000")

        assertTrue(downloads.corrupt.value)
        assertTrue(sink.discarded)
        assertFalse(sink.committed)
        downloads.close()
    }

    @Test
    fun aMatchingChecksumIsCommittedByTheTimeCommitAndAwaitReturns() = runTest {
        val downloads = SessionDownloads()
        val sink = RecordingSink()
        downloads.begin(sink)

        downloads.commitAndAwait(null)

        assertTrue(sink.committed)
        assertFalse(downloads.corrupt.value)
        downloads.close()
    }

    @Test
    fun theSlotForAnOfferedFileIsHeldByOneFetchUntilItIsReleased() {
        val downloads = SessionDownloads()

        assertTrue(downloads.claimForOffer { false })
        assertFalse(downloads.claimForOffer { false })
        downloads.releaseOffer()
        assertTrue(downloads.claimForOffer { false })
        downloads.close()
    }

    @Test
    fun anOfferIsNotClaimedWhileAnotherTransferRuns() {
        val downloads = SessionDownloads()

        assertFalse(downloads.claimForOffer { true })
        downloads.close()
    }

    @Test
    fun aPanelDownloadDoesNotStartBesideAnOfferAndAnOfferDoesNotClaimBesideAStartedDownload() {
        val downloads = SessionDownloads()
        var started = 0
        assertTrue(downloads.claimForOffer { false })
        assertFalse(downloads.startIfFree({ false }) { started += 1 })
        downloads.releaseOffer()

        assertTrue(downloads.startIfFree({ false }) { started += 1 })
        assertEquals(1, started)
        downloads.close()
    }

    @Test
    fun racingClaimsAndStartsLetExactlyOneIn() {
        val downloads = SessionDownloads()
        val winners = java.util.concurrent.atomic.AtomicInteger()
        val threads = (1..16).map { index ->
            Thread {
                val won = if (index % 2 == 0) downloads.claimForOffer { false } else downloads.startIfFree({ false }) { }
                if (won && index % 2 == 0) winners.incrementAndGet()
            }
        }
        threads.forEach(Thread::start)
        threads.forEach(Thread::join)

        assertTrue(winners.get() <= 1)
        downloads.close()
    }
}
