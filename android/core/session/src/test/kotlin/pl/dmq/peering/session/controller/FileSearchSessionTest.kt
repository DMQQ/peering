@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.controller

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.files.FileSearch
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.RemoteFileMatch
import pl.dmq.peering.wire.TerminalEvent
import pl.dmq.peering.wire.TerminalRequest

class FileSearchSessionTest {
    private fun TestScope.readyRig(mac: ScriptedMac): ControllerRig {
        val rig = ControllerRig(backgroundScope, testScheduler, ConnectTarget.Lan(ControllerRig.LAN_ADDRESS, ScriptedPairingHost.HOST_ID), mac)
        rig.controller.connect()
        pass()
        return rig
    }

    private fun TestScope.pass() {
        advanceTimeBy(100)
        runCurrent()
    }

    private fun ControllerRig.requests() = mac.connections.single().phoneFrames.ofKind(MessageKind.TerminalRequest)
        .map { TerminalRequest.parse(it.payload.decodeToString()) }

    private fun ControllerRig.answer(query: String, path: String) {
        val browser = requests().filterIsInstance<TerminalRequest.StartBrowser>().last().id
        val event = TerminalEvent.FileMatches(browser, query, listOf(RemoteFileMatch(path, false)))
        mac.connections.single().deliver(Frame(MessageKind.TerminalEvent, event.toJson().toByteArray()))
    }

    @Test
    fun onlyTheAnswerToTheCurrentQueryIsKept() = runTest {
        val rig = readyRig(ScriptedMac(declare = { it.copy(searchesFiles = true) }))

        assertTrue(rig.controller.searchFiles("no"))
        assertTrue(rig.controller.searchFiles("note"))
        pass()
        rig.answer("note", "/Users/x/note")
        rig.answer("no", "/Users/x/nope")
        pass()

        assertEquals(FileSearch("note", listOf(RemoteFileMatch("/Users/x/note", false))), rig.controller.files?.state?.value?.search)
    }

    @Test
    fun aHostThatCannotSearchIsNotAskedAndOneLetterIsTooShort() = runTest {
        val older = readyRig(ScriptedMac())
        assertFalse(older.controller.searchFiles("note"))
        val newer = readyRig(ScriptedMac(declare = { it.copy(searchesFiles = true) }))
        assertFalse(newer.controller.searchFiles("n"))
        pass()

        assertTrue(older.requests().none { it is TerminalRequest.SearchFiles })
        assertTrue(newer.requests().none { it is TerminalRequest.SearchFiles })
        assertNull(newer.controller.files?.state?.value?.search)
    }
}
