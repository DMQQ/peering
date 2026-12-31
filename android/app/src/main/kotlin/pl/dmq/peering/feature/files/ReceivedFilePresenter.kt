package pl.dmq.peering.feature.files

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.launch
import pl.dmq.peering.wire.FileOffer

/** Where the answer to one offered file stands. */
sealed interface ReceivedFileStage {
    data object Offered : ReceivedFileStage

    data object Fetching : ReceivedFileStage

    data class Failed(val reason: String?) : ReceivedFileStage

    data object Saved : ReceivedFileStage
}

/** The offer shown now and what is happening to it. */
data class ReceivedFileUi(val offer: FileOffer, val stage: ReceivedFileStage)

/** What the offer card asks of the session: the files offered, fetching one, and handing it to the person. */
interface ReceivedFilesPort {
    val offers: StateFlow<List<FileOffer>>

    /** Fetches the file onto this phone and hands it to the share sheet; null when it worked, else the reason, or an empty text when there is none to give. */
    suspend fun fetchAndShare(offer: FileOffer): String?

    fun cancelFetch()

    fun dismiss(id: String)
}

/**
 * The card for the file the computer offered. Nothing is fetched until Save: an offer can be large and the phone on mobile
 * data. A fetch that fails can be tried again, and an answer ends the offer for good.
 */
class ReceivedFilePresenter(private val port: ReceivedFilesPort, private val scope: CoroutineScope) {
    private data class Stage(val offerId: String?, val stage: ReceivedFileStage)

    private val stage = MutableStateFlow(Stage(null, ReceivedFileStage.Offered))
    private var fetching: Job? = null

    val current: StateFlow<ReceivedFileUi?> = combine(port.offers, stage) { offers, stage ->
        offers.firstOrNull()?.let { offer -> ReceivedFileUi(offer, stage.stage.takeIf { stage.offerId == offer.id } ?: ReceivedFileStage.Offered) }
    }.stateIn(scope, SharingStarted.Eagerly, null)

    fun save() {
        val offer = current.value?.offer ?: return
        if (fetching?.isActive == true) return
        stage.value = Stage(offer.id, ReceivedFileStage.Fetching)
        fetching = scope.launch {
            val failure = port.fetchAndShare(offer)
            stage.value = Stage(offer.id, if (failure == null) ReceivedFileStage.Saved else ReceivedFileStage.Failed(failure.ifEmpty { null }))
        }
    }

    /** Not now, or Cancel while fetching: the offer is answered and the fetch stops. */
    fun decline() {
        val offer = current.value?.offer ?: return
        if (fetching?.isActive == true) port.cancelFetch()
        fetching?.cancel()
        port.dismiss(offer.id)
    }

    /** The transfer for the toast. From Save on, a download is the offer's own and its card reports it. */
    fun toastTransfer(running: ActiveTransfer?): ActiveTransfer? = running?.takeUnless(::isOfTheOffer)

    /** Cancel on the toast, whose line can outlast the moment Save was pressed. A download that is the offer's ends through it, or the card would go on saying it was fetching. False when the transfer is not the offer's. */
    fun cancelledFromToast(transfer: ActiveTransfer): Boolean {
        if (!isOfTheOffer(transfer)) return false
        decline()
        return true
    }

    private fun isOfTheOffer(transfer: ActiveTransfer): Boolean = transfer.isDownload && current.value?.stage == ReceivedFileStage.Fetching

    fun finish() = current.value?.offer?.let { port.dismiss(it.id) }
}
