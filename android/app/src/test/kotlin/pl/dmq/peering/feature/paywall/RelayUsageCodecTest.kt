package pl.dmq.peering.feature.paywall

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.relay.RelayRemainingReport
import pl.dmq.peering.session.relay.RelaySpan

class RelayUsageCodecTest {
    @Test
    fun `a record reads back as it was written`() {
        val record = RelayUsageRecord(listOf(RelaySpan(10.0, 20.0), RelaySpan(30.0, 45.5)), RelayRemainingReport(1_703.0, 99.0))

        assertEquals(record, RelayUsageCodec.decode(RelayUsageCodec.encode(record)))
    }

    @Test
    fun `an empty record and garbage both read as no record`() {
        assertEquals(RelayUsageRecord(), RelayUsageCodec.decode(RelayUsageCodec.encode(RelayUsageRecord())))
        assertEquals(RelayUsageRecord(), RelayUsageCodec.decode("nonsense"))
        assertEquals(RelayUsageRecord(), RelayUsageCodec.decode(null))
    }
}
