package pl.dmq.peering.wire

import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class HostVersionHelloTest {
    @Test
    fun serverHelloReadsTheHostBuildAndSystemVersion() {
        val hello = WireJson.decodeFromString<ServerHello>(
            """{"serverID":"s","hostName":"Mac","protocolVersion":21,"alreadyPaired":true,
            "hostAppVersion":"1.9.2","hostModel":"iMac19,1","hostAppBuild":"412","hostSystemVersion":"15.2.1",
            "answersPathPings":true,"acceptsClientCandidates":true,"supportsStreams":false,"supportsDirectInput":true}""",
        )
        assertEquals("1.9.2", hello.hostAppVersion)
        assertEquals("412", hello.hostAppBuild)
        assertEquals("15.2.1", hello.hostSystemVersion)
        assertEquals("iMac19,1", hello.hostModel)
        assertEquals(true, hello.answersPathPings)
        assertEquals(true, hello.acceptsClientCandidates)
        assertEquals(false, hello.supportsStreams)
        assertEquals(true, hello.supportsDirectInput)
    }

    @Test
    fun serverHelloFromBeforeTheVersionFieldsLeavesThemAbsent() {
        val hello = WireJson.decodeFromString<ServerHello>("""{"serverID":"s","hostName":"Mac","protocolVersion":20,"alreadyPaired":false}""")
        assertNull(hello.hostAppVersion)
        assertNull(hello.hostAppBuild)
        assertNull(hello.hostSystemVersion)
        assertNull(hello.hostModel)
        assertNull(hello.answersPathPings)
        assertNull(hello.acceptsClientCandidates)
    }

    @Test
    fun clientHelloSaysNothingAboutWallpaperOrFileOffersUnlessAsked() {
        val json = WireJson.encodeToString(ClientHello("c", "Phone", 21, wantsPairing = false))
        assertFalse(json.contains("readsWallpaper"))
        assertFalse(json.contains("acceptsFileOffers"))
    }

    @Test
    fun clientHelloCarriesTheCapabilityFlagsWhenSet() {
        val json = WireJson.encodeToString(ClientHello("c", "Phone", 21, wantsPairing = false, readsWallpaper = true, acceptsFileOffers = true))
        assertTrue(json.contains("\"readsWallpaper\":true"))
        assertTrue(json.contains("\"acceptsFileOffers\":true"))
    }

    @Test
    fun theNewMessageKindsUseTheBytesTheMacUses() {
        assertEquals(MessageKind.FrontmostApp, MessageKind.fromByte(0x2A))
        assertEquals(MessageKind.PathPing, MessageKind.fromByte(0x2B))
        assertEquals(MessageKind.PathPong, MessageKind.fromByte(0x2C))
        assertEquals(MessageKind.Wallpaper, MessageKind.fromByte(0x2D))
        assertEquals(MessageKind.FileOffer, MessageKind.fromByte(0x2E))
    }
}
