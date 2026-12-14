package pl.dmq.peering.feature.paywall

import pl.dmq.peering.session.relay.RelayRemainingReport
import pl.dmq.peering.session.relay.RelaySpan

/** What the phone keeps of relay time between launches: the finished relayed stretches, and the relay's last count of the time left. */
data class RelayUsageRecord(val spans: List<RelaySpan> = emptyList(), val report: RelayRemainingReport? = null)

/** Where the relay time record is kept between launches. */
interface RelayUsageStore {
    fun load(): RelayUsageRecord

    fun save(record: RelayUsageRecord)
}

/** The record as one line of text. Anything that does not parse reads as no record. */
object RelayUsageCodec {
    private const val PART = ";"
    private const val SPAN = ","

    fun encode(record: RelayUsageRecord): String {
        val report = record.report?.let { "${it.seconds}$SPAN${it.receivedAtSeconds}" }.orEmpty()
        val spans = record.spans.joinToString("|") { "${it.startSeconds}$SPAN${it.endSeconds}" }
        return report + PART + spans
    }

    fun decode(text: String?): RelayUsageRecord {
        val parts = text?.split(PART) ?: return RelayUsageRecord()
        if (parts.size != 2) return RelayUsageRecord()
        val report = pair(parts[0])?.let { RelayRemainingReport(it.first, it.second) }
        val spans = parts[1].split("|").mapNotNull { piece -> pair(piece)?.let { RelaySpan(it.first, it.second) } }
        return RelayUsageRecord(spans, report)
    }

    private fun pair(text: String): Pair<Double, Double>? {
        val numbers = text.split(SPAN).map { it.toDoubleOrNull() ?: return null }
        return if (numbers.size == 2) numbers[0] to numbers[1] else null
    }
}
