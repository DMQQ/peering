package pl.dmq.peering.session.connection

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.wire.AddVirtualDisplay
import pl.dmq.peering.wire.HostSettings
import pl.dmq.peering.wire.RaiseApplication
import pl.dmq.peering.wire.SetHostSettings
import pl.dmq.peering.wire.RemoveVirtualDisplay
import pl.dmq.peering.wire.RenameVirtualDisplay
import pl.dmq.peering.wire.ServerHello
import pl.dmq.peering.wire.WireJson

class HostCapabilityTest {
    private val olderHello = """{"serverID":"a","hostName":"b","protocolVersion":21,"alreadyPaired":true}"""
    private val newerHello = """{"serverID":"a","hostName":"b","protocolVersion":21,"alreadyPaired":true,""" +
        """"supportsVirtualDisplayManagement":true,"raisesApplications":true,"searchesFiles":true,"acceptsHostSettings":true}"""
    private val optional = listOf(
        HostCapability.ManagesVirtualDisplays,
        HostCapability.RaisesApplications,
        HostCapability.SearchesFiles,
        HostCapability.AcceptsHostSettings,
    )
    private val displayCommands = listOf(AddVirtualDisplay("", 1, 2, false), RemoveVirtualDisplay(4), RenameVirtualDisplay(4, "Desk"))

    private fun hello(json: String) = WireJson.decodeFromString(ServerHello.serializer(), json)

    @Test
    fun aHostThatDoesNotMentionAFeatureDoesNotHaveIt() {
        assertEquals(emptyList<HostCapability>(), optional.filter { it.declaredBy(hello(olderHello)) })
    }

    @Test
    fun aHostThatDeclaresThemHasThem() {
        assertEquals(optional, optional.filter { it.declaredBy(hello(newerHello)) })
    }

    @Test
    fun raisingAndHostSettingsNeedTheHostsDeclaration() {
        for (command in listOf(RaiseApplication("com.a"), SetHostSettings(HostSettings()))) {
            assertNull(SessionCommands(hello(olderHello)).send(command))
            assertNotNull(SessionCommands(hello(newerHello)).send(command))
        }
    }

    @Test
    fun virtualDisplayCommandsNeedTheHostsDeclaration() {
        val older = SessionCommands(hello(olderHello))
        val newer = SessionCommands(hello(newerHello))

        for (command in displayCommands) {
            assertNull(older.send(command))
            assertNotNull(newer.send(command))
        }
    }
}
