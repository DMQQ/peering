package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Test

class AgentTabOrderTest {
    private val a = "a"
    private val b = "b"
    private val c = "c"
    private val d = "d"

    @Test
    fun `the remembered order wins and new chats follow it`() {
        assertEquals(listOf(c, a, b, d), AgentTabOrder.applied(listOf(c, a), listOf(a, b, c, d)))
    }

    @Test
    fun `a chat that is gone leaves no gap`() {
        assertEquals(listOf(c, a), AgentTabOrder.applied(listOf(d, c, a), listOf(a, c)))
    }

    @Test
    fun `dragging forward lands after the target`() {
        assertEquals(listOf(b, c, a, d), AgentTabOrder.moving(a, c, listOf(a, b, c, d)))
    }

    @Test
    fun `dragging backward lands before the target`() {
        assertEquals(listOf(a, d, b, c), AgentTabOrder.moving(d, b, listOf(a, b, c, d)))
    }

    @Test
    fun `dropping on itself or a stranger changes nothing`() {
        assertEquals(listOf(a, b), AgentTabOrder.moving(a, a, listOf(a, b)))
        assertEquals(listOf(a, b), AgentTabOrder.moving(a, c, listOf(a, b)))
    }
}
