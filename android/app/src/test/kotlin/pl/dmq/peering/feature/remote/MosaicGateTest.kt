package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.KeyDown
import pl.dmq.peering.wire.Modifiers
import pl.dmq.peering.wire.SpaceDirection
import pl.dmq.peering.wire.SwitchSpace

class MosaicGateTest {
    private val left = CaptureSource.Window(1)
    private val sink = RecordingCommandSink()

    @Test
    fun `the gate drops keys and points while a mosaic is up but lets Space switching and the source change through`() {
        var showing = true
        val gate = MosaicGate(sink) { showing }

        gate.send(KeyDown(36, Modifiers(0)))
        gate.send(SwitchSpace(SpaceDirection.LEFT))
        gate.send(pl.dmq.peering.wire.SetCaptureSource(left))
        showing = false
        gate.send(KeyDown(36, Modifiers(0)))

        assertEquals(
            listOf(SwitchSpace(SpaceDirection.LEFT), pl.dmq.peering.wire.SetCaptureSource(left), KeyDown(36, Modifiers(0))),
            sink.sent,
        )
    }
}
