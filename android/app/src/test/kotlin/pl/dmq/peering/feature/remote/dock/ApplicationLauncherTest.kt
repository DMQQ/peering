package pl.dmq.peering.feature.remote.dock

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.feature.remote.RecordingCommandSink
import pl.dmq.peering.wire.LaunchApplication

class ApplicationLauncherTest {
    private val sink = RecordingCommandSink()
    private var now = 10.0
    private val launcher = ApplicationLauncher(sink, usage = null) { now }

    @Test
    fun aSecondRequestWhileTheFirstIsPendingIsNotSent() {
        assertTrue(launcher.open("a", shownApplication = null))
        assertFalse(launcher.open("a", shownApplication = null))

        assertEquals(listOf(LaunchApplication("a")), sink.sent)
    }

    @Test
    fun anotherAppCanBeAskedForMeanwhile() {
        launcher.open("a", null)

        assertTrue(launcher.open("b", null))
        assertEquals(2, sink.sent.size)
    }

    @Test
    fun anAppThatArrivedCanBeAskedForAgain() {
        launcher.open("a", null)

        assertTrue(launcher.open("a", shownApplication = "a"))
    }

    @Test
    fun pruningMakesTheLaunchesFlowEmptyOnceTheWaitIsOver() {
        launcher.open("a", null)
        now += PendingLaunches.TIMEOUT_SECONDS + 1
        launcher.prune()

        assertTrue(launcher.launches.value.isEmpty)
    }
}
