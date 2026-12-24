package pl.dmq.peering.session.tabs

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.testing.FakeVideoSink
import pl.dmq.peering.wire.VideoCodec
import pl.dmq.peering.wire.VideoStreamConfig

class GatedVideoSinkTest {
    private val shared = FakeVideoSink()
    private val gate = GatedVideoSink(shared)
    private val config = VideoStreamConfig(sourceID = "display", codec = VideoCodec.H264, pixelWidth = 100, pixelHeight = 50, parameterSets = emptyList())

    @Test
    fun `a hidden session's stream does not reach the screen until it is shown`() {
        gate.onConfig(config)
        assertEquals(emptyList<VideoStreamConfig>(), shared.configs)

        gate.show()

        assertEquals(listOf(config), shared.configs)
    }

    @Test
    fun `a stream that ended is not replayed`() {
        gate.onConfig(config)
        gate.onStop()

        gate.show()

        assertEquals(emptyList<VideoStreamConfig>(), shared.configs)
    }
}
