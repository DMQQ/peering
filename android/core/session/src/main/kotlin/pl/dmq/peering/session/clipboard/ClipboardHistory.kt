package pl.dmq.peering.session.clipboard

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import pl.dmq.peering.wire.MAX_CLIPBOARD_IMAGE_BYTES
import java.util.concurrent.Executor
import java.util.concurrent.atomic.AtomicLong

/**
 * What the phone kept of the clipboards that moved, newest first. Text survives a relaunch when a [store] is given,
 * as on the iPhone; pictures stay in memory, bounded by [imageBudgetBytes] across the list. A repeat moves to the top.
 * A secret is never kept. [writes] runs the saves, one at a time and in order.
 */
class ClipboardHistory(
    private val store: ClipboardHistoryStore? = null,
    private val nowMillis: () -> Long = System::currentTimeMillis,
    private val limit: Int = DEFAULT_LIMIT,
    private val imageBudgetBytes: Int = DEFAULT_IMAGE_BUDGET_BYTES,
    private val writes: Executor = Executor(Runnable::run),
) {
    private val nextId = AtomicLong(1)
    private val secret = ConcealedClipboard()
    private var isLoaded = store == null
    private val mutable = MutableStateFlow(emptyList<ClipboardEntry>())
    val entries: StateFlow<List<ClipboardEntry>> = mutable.asStateFlow()

    /** Puts what was stored earlier behind what is already here. Tried again at each use, since the sealed store can refuse for a while. */
    @Synchronized
    fun open() {
        if (isLoaded) return
        val stored = store?.load() ?: return
        isLoaded = true
        val older = stored.map { ClipboardEntry(nextId.getAndIncrement(), ClipboardContent.Text(it.text), it.at, it.direction) }
        val recorded = mutable.value
        mutable.update { current ->
            val fresh = older.filterNot { old -> secret.holds(old.content) || current.any { it.content == old.content } }
            (current + fresh).take(limit)
        }
        if (recorded.isNotEmpty()) persist()
    }

    /** Files what the computer sent and answers with it as it is to be shown. */
    fun received(content: ClipboardContent): ClipboardContent {
        val shown = secret.received(content)
        record(shown, ClipboardDirection.FROM_COMPUTER)
        return shown
    }

    /** Marks something the phone holds as secret before it is sent. */
    fun conceal(content: ClipboardContent) = secret.remember(content)

    /** A secret an earlier build kept before it could tell is dropped. */
    fun record(content: ClipboardContent, direction: ClipboardDirection) {
        open()
        if (content.isConcealed || secret.holds(content)) return forget { it.content.holdsTheSameAs(content) }
        if (!remembers(content)) return
        val entry = ClipboardEntry(nextId.getAndIncrement(), content, nowMillis(), direction)
        mutable.update { current -> withinBudget((listOf(entry) + current.filterNot { it.content == content }).take(limit)) }
        persist()
    }

    fun remove(id: Long) {
        open()
        forget { it.id == id }
    }

    fun clear() {
        open()
        forget { true }
    }

    private fun forget(isForgotten: (ClipboardEntry) -> Boolean) {
        if (mutable.value.none(isForgotten)) return
        mutable.update { current -> current.filterNot(isForgotten) }
        persist()
    }

    private fun remembers(content: ClipboardContent): Boolean = when (content) {
        is ClipboardContent.Text -> content.text.isNotBlank() && content.text.toByteArray().size <= MAX_TEXT_BYTES
        is ClipboardContent.Image -> content.png.isNotEmpty() && content.png.size <= MAX_CLIPBOARD_IMAGE_BYTES
    }

    /** Drops the oldest pictures until the rest fit; the newest entry is never the one dropped. */
    private fun withinBudget(entries: List<ClipboardEntry>): List<ClipboardEntry> {
        var total = entries.sumOf { (it.content as? ClipboardContent.Image)?.png?.size ?: 0 }
        val dropped = mutableSetOf<Long>()
        for (entry in entries.asReversed()) {
            if (total <= imageBudgetBytes || entry === entries.first()) break
            val image = entry.content as? ClipboardContent.Image ?: continue
            total -= image.png.size
            dropped += entry.id
        }
        return entries.filterNot { it.id in dropped }
    }

    private fun persist() {
        val kept = store ?: return
        writes.execute {
            if (synchronized(this) { isLoaded }) kept.save(texts())
        }
    }

    private fun texts(): List<StoredClipboardText> = mutable.value.mapNotNull { entry ->
        (entry.content as? ClipboardContent.Text)?.let { StoredClipboardText(it.text, entry.atMillis, entry.direction) }
    }

    companion object {
        const val DEFAULT_LIMIT = 25
        const val DEFAULT_IMAGE_BUDGET_BYTES = 32 * 1024 * 1024

        /** The iPhone keeps no text over this, since the stored list is decoded in full at every launch. */
        const val MAX_TEXT_BYTES = 100_000
    }
}
