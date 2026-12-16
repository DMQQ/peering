package pl.dmq.peering.feature.share

import org.junit.Assert.assertEquals
import org.junit.Test

class SharedFilesTest {
    private val own = "pl.dmq.peering.shared"

    private fun parse(action: String?, single: String? = null, multiple: List<String> = emptyList(), clip: List<String> = emptyList()) =
        SharedFiles.parse(action, single, multiple, clip, own)

    @Test
    fun aSingleShareYieldsItsStream() {
        assertEquals(listOf("content://media/external/1"), parse(SharedFiles.SEND, single = "content://media/external/1"))
    }

    @Test
    fun aSingleShareWithNoStreamFallsBackToTheFirstClipItem() {
        assertEquals(listOf("content://docs/a"), parse(SharedFiles.SEND, clip = listOf("content://docs/a", "content://docs/b")))
    }

    @Test
    fun aMultipleShareKeepsItsOrderAndDropsRepeats() {
        val shared = listOf("content://docs/b", "content://docs/a", "content://docs/b")
        assertEquals(listOf("content://docs/b", "content://docs/a"), parse(SharedFiles.SEND_MULTIPLE, multiple = shared))
    }

    @Test
    fun anyOtherActionSharesNothing() {
        assertEquals(emptyList<String>(), parse("android.intent.action.VIEW", single = "content://docs/a"))
        assertEquals(emptyList<String>(), parse(null, single = "content://docs/a"))
    }

    @Test
    fun aFileAddressIsRefusedSinceItCouldNameThisAppsPrivateFiles() {
        assertEquals(emptyList<String>(), parse(SharedFiles.SEND, single = "file:///data/data/pl.dmq.peering/shared_prefs/peering.xml"))
    }

    @Test
    fun thisAppsOwnProviderIsRefusedInAnyCase() {
        assertEquals(emptyList<String>(), parse(SharedFiles.SEND, single = "content://pl.dmq.peering.shared/sent/a.png"))
        assertEquals(emptyList<String>(), parse(SharedFiles.SEND, single = "CONTENT://PL.DMQ.PEERING.SHARED/sent/a.png"))
        assertEquals(emptyList<String>(), parse(SharedFiles.SEND, single = "content://10@pl.dmq.peering.shared/sent/a.png"))
    }

    @Test
    fun anAddressWithAUserIdIsKeptWhenItIsAnotherProvider() {
        assertEquals(listOf("content://10@media/external/1"), parse(SharedFiles.SEND, single = "content://10@media/external/1"))
    }

    @Test
    fun aShareIsCutAtTheLimit() {
        val many = (1..SharedFiles.LIMIT + 20).map { "content://docs/$it" }
        assertEquals(SharedFiles.LIMIT, parse(SharedFiles.SEND_MULTIPLE, multiple = many).size)
    }

    @Test
    fun aMultipleShareWithNoStreamsFallsBackToTheClip() {
        assertEquals(listOf("content://docs/a"), parse(SharedFiles.SEND_MULTIPLE, clip = listOf("content://docs/a")))
    }
}
