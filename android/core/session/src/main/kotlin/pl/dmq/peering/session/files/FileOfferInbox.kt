package pl.dmq.peering.session.files

import pl.dmq.peering.wire.FileOffer

/** The files the Mac has offered and the person has not answered. The same offer sent twice is listed once. */
class FileOfferInbox {
    var offers: List<FileOffer> = emptyList()
        private set

    fun add(offer: FileOffer) {
        if (offers.any { it.id == offer.id }) return
        offers = (offers + offer).takeLast(MAX_OFFERS)
    }

    fun dismiss(id: String) {
        offers = offers.filterNot { it.id == id }
    }

    companion object {
        /** A host that offers without end must not grow the list without end. */
        const val MAX_OFFERS = 20
    }
}
