package pl.dmq.peering.session.controller

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.connection.SessionCommands
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.testing.FakeVideoSink
import pl.dmq.peering.session.video.SourceSelection
import pl.dmq.peering.session.video.VideoLanes
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.NoticeCode
import pl.dmq.peering.wire.ServerHello

class PasswordPromptRoutingTest {
    private val clock = object : Clock {
        override fun monotonicSeconds() = 0.0

        override fun unixSeconds() = 0L
    }
    private val router = FrameRouter(
        liveness = LivenessMonitor(clock),
        commands = SessionCommands(ServerHello(serverID = "s", hostName = "h", protocolVersion = 21, alreadyPaired = true)),
        lanes = VideoLanes(FakeVideoSink(), clock, PeerAddress("relay", 1), ByteArray(16)),
        selection = SourceSelection(),
        agent = null,
        files = null,
        terminals = null,
    )

    private fun notice(json: String) = router.route(Frame(MessageKind.Notice, json.toByteArray()))

    @Test
    fun aPromptOutsideThePictureNamesTheDisplayToShow() {
        val events = notice("""{"message":"asking","code":"prompt-outside-picture","promptDisplayID":3}""")

        assertEquals(listOf<SessionEvent>(SessionEvent.Notice("asking"), SessionEvent.HostPasswordPrompt(3)), events.drop(1))
    }

    @Test
    fun aPromptCarriesTheMacsOwnWordsWhenItSentThem() {
        val events = notice("""{"message":"asking","code":"prompt-outside-picture","promptDisplayID":3,"promptText":"Safari wants to make changes."}""")

        assertEquals(SessionEvent.HostPasswordPrompt(3, "Safari wants to make changes."), events.last())
    }

    @Test
    fun wordsOnANoticeThatIsNotAPromptAreNotShown() {
        val events = notice("""{"message":"locked","code":"screen-locked","lockedDisplayID":1,"promptText":"stale"}""")

        assertEquals(SessionEvent.HostPasswordPrompt(null, null), events.last())
    }

    @Test
    fun aLockNoticeEndsAPromptEvenWhenItCarriesADisplay() {
        val events = notice("""{"message":"locked","code":"screen-locked","lockedDisplayID":1,"promptDisplayID":2}""")

        assertEquals(SessionEvent.HostPasswordPrompt(null), events.last())
    }

    @Test
    fun aClearedNoticeEndsThePrompt() {
        assertEquals(SessionEvent.HostPasswordPrompt(null), notice("{}").last())
    }

    @Test
    fun aNoticeFromAnOlderHostWithoutACodeIsPlainText() {
        val events = notice("""{"message":"This Mac is locked.","lockedDisplayID":1}""")

        assertEquals(listOf<SessionEvent>(SessionEvent.Notice("This Mac is locked."), SessionEvent.HostPasswordPrompt(null)), events.drop(1))
    }

    @Test
    fun aLockNoticeIsPassedOnWithItsCodeAndDisplay() {
        val standing = (notice("""{"message":"locked","code":"screen-locked","lockedDisplayID":1}""").first() as SessionEvent.HostNotice).notice

        assertEquals(1L, standing?.lockedDisplayID)
        assertEquals(NoticeCode.ScreenLocked, standing?.knownCode)
    }

    @Test
    fun aClearedNoticeStandsForNothing() {
        assertEquals(SessionEvent.HostNotice(null), notice("{}").first())
    }
}
