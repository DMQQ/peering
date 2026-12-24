package pl.dmq.peering.wire

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class NewCommandsTest {
    private val vectors = listOf<Pair<RemoteCommand, String>>(
        RaiseApplication("com.a", 12) to """{"raiseApplication":{"bundleIdentifier":"com.a","windowID":12}}""",
        RaiseApplication("com.a") to """{"raiseApplication":{"bundleIdentifier":"com.a"}}""",
        SetHostSettings(HostSettings(captureResolution = "full", captureFrameRate = 30)) to
            """{"setHostSettings":{"_0":{"captureResolution":"full","captureFrameRate":30}}}""",
        SetHostSettings(HostSettings()) to """{"setHostSettings":{"_0":{}}}""",
        SetAudioEnabled(false) to """{"setAudioEnabled":{"_0":false}}""",
        SetParityGroup(6) to """{"setParityGroup":{"_0":6}}""",
    )

    @Test
    fun eachTravelsAsTheMacWritesIt() {
        for ((command, json) in vectors) {
            assertTrue("$command wrote ${command.toJson()}", jsonEquals(command.toJson(), json))
            assertEquals(command, RemoteCommand.parse(json))
        }
    }

    @Test
    fun onlyRaisingAnApplicationMustSurviveAFullQueueAndNoneIsInput() {
        for ((command, _) in vectors) {
            assertEquals(command.toString(), command is RaiseApplication, command.isCritical)
            assertEquals(Coalescing.NONE, command.coalescing)
            assertFalse(command.isUserInput)
        }
    }
}
