package pl.dmq.peering.feature.files

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.wire.FileOffer

@OptIn(ExperimentalCoroutinesApi::class)
class ReceivedFilePresenterTest {
    private class FakePort : ReceivedFilesPort {
        override val offers = MutableStateFlow<List<FileOffer>>(emptyList())
        val fetched = mutableListOf<String>()
        val dismissed = mutableListOf<String>()
        var cancels = 0
        var gate: CompletableDeferred<String?> = CompletableDeferred()

        override suspend fun fetchAndShare(offer: FileOffer): String? {
            fetched += offer.id
            return gate.await()
        }

        override fun cancelFetch() {
            cancels++
        }

        override fun dismiss(id: String) {
            dismissed += id
            offers.value = offers.value.filterNot { it.id == id }
        }
    }

    private val offer = FileOffer("o1", "report.pdf", "/Users/me/report.pdf", 1_000, isFolder = false)
    private val port = FakePort().apply { offers.value = listOf(offer) }

    @Test
    fun `an offer is shown as offered and nothing is fetched until Save`() = runTest(UnconfinedTestDispatcher()) {
        val presenter = ReceivedFilePresenter(port, backgroundScope)

        assertEquals(ReceivedFileUi(offer, ReceivedFileStage.Offered), presenter.current.value)
        assertEquals(emptyList<String>(), port.fetched)
    }

    @Test
    fun `Save fetches the file and ends saved when it worked`() = runTest(UnconfinedTestDispatcher()) {
        val presenter = ReceivedFilePresenter(port, backgroundScope)

        presenter.save()
        assertEquals(ReceivedFileStage.Fetching, presenter.current.value?.stage)
        port.gate.complete(null)

        assertEquals(ReceivedFileStage.Saved, presenter.current.value?.stage)
        assertEquals(listOf("o1"), port.fetched)
    }

    @Test
    fun `a failed fetch keeps the offer and Save tries it again`() = runTest(UnconfinedTestDispatcher()) {
        val presenter = ReceivedFilePresenter(port, backgroundScope)
        presenter.save()
        port.gate.complete("no space")
        assertEquals(ReceivedFileStage.Failed("no space"), presenter.current.value?.stage)

        port.gate = CompletableDeferred()
        presenter.save()

        assertEquals(ReceivedFileStage.Fetching, presenter.current.value?.stage)
        assertEquals(listOf("o1", "o1"), port.fetched)
    }

    @Test
    fun `declining while fetching stops the fetch and answers the offer`() = runTest(UnconfinedTestDispatcher()) {
        val presenter = ReceivedFilePresenter(port, backgroundScope)
        presenter.save()

        presenter.decline()

        assertEquals(1, port.cancels)
        assertEquals(listOf("o1"), port.dismissed)
        assertNull(presenter.current.value)
    }

    @Test
    fun `the download of a saved offer is left to its card and any other transfer to the toast`() = runTest(UnconfinedTestDispatcher()) {
        val presenter = ReceivedFilePresenter(port, backgroundScope)
        val download = ActiveTransfer.Download("report.pdf", 10)
        val upload = ActiveTransfer.Upload("photo.jpg")
        assertEquals(download, presenter.toastTransfer(download))

        presenter.save()
        assertNull(presenter.toastTransfer(download))
        assertNull(presenter.toastTransfer(ActiveTransfer.Zipping("Folder")))
        assertEquals(upload, presenter.toastTransfer(upload))

        port.gate.complete(null)
        assertEquals(download, presenter.toastTransfer(download))
    }

    @Test
    fun `Cancel in the toast ends the offer whose file it was`() = runTest(UnconfinedTestDispatcher()) {
        val presenter = ReceivedFilePresenter(port, backgroundScope)
        presenter.save()

        assertEquals(false, presenter.cancelledFromToast(ActiveTransfer.Upload("photo.jpg")))
        assertEquals(emptyList<String>(), port.dismissed)

        assertEquals(true, presenter.cancelledFromToast(ActiveTransfer.Download("report.pdf", 10)))
        assertEquals(1, port.cancels)
        assertEquals(listOf("o1"), port.dismissed)
    }

    @Test
    fun `Cancel in the toast leaves an offer nobody answered`() = runTest(UnconfinedTestDispatcher()) {
        val presenter = ReceivedFilePresenter(port, backgroundScope)

        assertEquals(false, presenter.cancelledFromToast(ActiveTransfer.Download("other.pdf", 10)))
        assertEquals(emptyList<String>(), port.dismissed)
    }

    @Test
    fun `a second Save while one is fetching does nothing`() = runTest(UnconfinedTestDispatcher()) {
        val presenter = ReceivedFilePresenter(port, backgroundScope)
        presenter.save()
        presenter.save()

        assertEquals(listOf("o1"), port.fetched)
    }

    @Test
    fun `the next offer starts as offered after the first is answered`() = runTest(UnconfinedTestDispatcher()) {
        val second = FileOffer("o2", "Folder", "/Users/me/Folder", null, isFolder = true)
        port.offers.value = listOf(offer, second)
        val presenter = ReceivedFilePresenter(port, backgroundScope)
        presenter.save()
        port.gate.complete(null)
        presenter.finish()

        assertEquals(ReceivedFileUi(second, ReceivedFileStage.Offered), presenter.current.value)
    }
}
