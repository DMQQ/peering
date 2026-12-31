package pl.dmq.peering.session.controller

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.controller.DropStreak.Verdict.Retry
import pl.dmq.peering.session.controller.DropStreak.Verdict.Stop

class DropStreakTest {
    private val streak = DropStreak()

    private fun drop(how: LostLink = LostLink.Silent, ran: Double = 50.0, picture: Double = 20.0) = streak.linkLost(how, LinkRun(ran, picture))

    @Test
    fun twoSilentDropsAreRetriedAndTheThirdStops() {
        assertEquals(listOf(Retry, Retry, Stop), List(3) { drop() })
    }

    @Test
    fun aSessionThatRanTwoMinutesBreaksTheStreak() {
        repeat(2) { drop() }

        assertEquals(listOf(Retry, Retry, Retry, Stop), listOf(drop(ran = 120.0), drop(), drop(), drop()))
    }

    @Test
    fun aSessionThatKeptAPictureForAMinuteBreaksTheStreak() {
        repeat(2) { drop() }

        assertEquals(listOf(Retry, Retry, Retry, Stop), listOf(drop(ran = 90.0, picture = 60.0), drop(), drop(), drop()))
    }

    @Test
    fun anEndingThatIsNotSilentBreaksTheStreak() {
        for (how in listOf(LostLink.ClosedByHost, LostLink.NoPicture)) {
            repeat(2) { drop() }
            assertEquals(Retry, drop(how))
        }
        assertEquals(listOf(Retry, Retry, Stop), List(3) { drop() })
    }

    @Test
    fun aMoveToAnotherPathNeitherCountsNorBreaksTheStreak() {
        repeat(2) { drop() }

        assertEquals(Retry, drop(LostLink.LeftForAnotherPath))
        assertEquals(Stop, drop())
    }
}
