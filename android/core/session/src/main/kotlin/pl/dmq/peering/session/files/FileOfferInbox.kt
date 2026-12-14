package pl.dmq.peering.session.files

import pl.dmq.peering.wire.FileOffer

/**
 * The files the Mac has offered and the person has not answered. The same offer sent twice is listed once, and one the person
 * answered stays gone when the host sends it again. Offers arrive on the link's coroutine and are answered from the caller's
 * thread, so every access holds one lock.
 */
class FileOfferInbox {
    private val lock = Any()
    private var listed: List<FileOffer> = emptyList()
    private val answered = LinkedHashSet<String>()

    val offers: List<FileOffer> get() = synchronized(lock) { listed }

    fun add(offer: FileOffer) = synchronized(lock) {
        if (offer.id in answered || listed.any { it.id == offer.id }) return@synchronized
        listed = (listed + offer).takeLast(MAX_OFFERS)
    }

    fun dismiss(id: String) = synchronized(lock) {
        listed = listed.filterNot { it.id == id }
        answered += id
        while (answered.size > MAX_ANSWERED) answered.remove(answered.first())
    }

    companion object {
        /** A host that offers without end must not grow the list without end. */
        const val MAX_OFFERS = 20

        /** Enough to recognise a resent offer, few enough that the memory of answers stays bounded. */
        const val MAX_ANSWERED = 200
    }
}
