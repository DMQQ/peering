package pl.dmq.peering.session.files

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.wire.FileOffer

class FileOfferInboxTest {
    private fun offer(id: String) = FileOffer(id, "name $id", "/p/$id", 1, false)

    @Test
    fun theSameOfferSentTwiceIsListedOnce() {
        val inbox = FileOfferInbox()
        inbox.add(offer("a"))
        inbox.add(offer("a"))

        assertEquals(listOf(offer("a")), inbox.offers)
    }

    @Test
    fun dismissingRemovesOnlyThatOffer() {
        val inbox = FileOfferInbox()
        inbox.add(offer("a"))
        inbox.add(offer("b"))
        inbox.dismiss("a")

        assertEquals(listOf(offer("b")), inbox.offers)
    }

    @Test
    fun theOldestOfferGoesFirstWhenTheListIsFull() {
        val inbox = FileOfferInbox()
        repeat(FileOfferInbox.MAX_OFFERS + 1) { inbox.add(offer("f$it")) }

        assertEquals(FileOfferInbox.MAX_OFFERS, inbox.offers.size)
        assertEquals("f1", inbox.offers.first().id)
    }

    @Test
    fun anOfferTheHostSendsAgainAfterItWasDismissedStaysGone() {
        val inbox = FileOfferInbox()
        inbox.add(offer("a"))
        inbox.dismiss("a")
        inbox.add(offer("a"))

        assertEquals(emptyList<FileOffer>(), inbox.offers)
    }

    @Test
    fun offersAddedAndDismissedFromTwoThreadsAreNeitherLostNorDuplicated() {
        val inbox = FileOfferInbox()
        val adding = Thread { repeat(15) { inbox.add(offer("keep$it")) } }
        val dismissing = Thread { repeat(500) { inbox.dismiss("never$it") } }
        adding.start()
        dismissing.start()
        adding.join()
        dismissing.join()

        assertEquals(15, inbox.offers.size)
    }
}
