package pl.dmq.peering.session.connection

import java.util.concurrent.atomic.AtomicReference
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind

class LivenessMonitorThreadsTest {
    private val clock = object : Clock {
        override fun monotonicSeconds(): Double = System.nanoTime() / 1e9
        override fun unixSeconds(): Long = 0
    }

    @Test
    fun pingsPongsAndResetsFromSeveralThreadsNeverThrow() {
        val monitor = LivenessMonitor(clock)
        val failure = AtomicReference<Throwable?>(null)
        fun worker(body: () -> Unit) = Thread {
            try {
                repeat(20_000) { body() }
            } catch (thrown: Throwable) {
                failure.set(thrown)
            }
        }
        val threads = listOf(
            worker { monitor.nextPing() },
            worker { monitor.nextPing() },
            worker { monitor.onPong(Frame(MessageKind.Pong, "{\"sequence\":1}".toByteArray())) },
            worker { monitor.smoothedLatencyMillis() },
            worker { monitor.resetSilence() },
        )
        threads.forEach(Thread::start)
        threads.forEach(Thread::join)

        assertNull(failure.get())
    }
}
