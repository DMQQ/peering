package pl.dmq.peering.session.screen.layout

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.wire.Modifiers

class SideKeyChoiceTest {
    private val command = SideKeyChoice.back.modifiers
    private val find = SideKey("general.find", 3, command)

    private fun id(bundle: String?) = SideKeyChoice.action(bundle)?.id

    @Test
    fun `a browser keeps back`() = assertNull(id("com.apple.Safari"))

    @Test
    fun `a video player gets play or pause`() = assertEquals("side.playpause", id("org.videolan.vlc"))

    @Test
    fun `an editor gets undo by prefix`() = assertEquals("general.undo", id("com.jetbrains.intellij"))

    @Test
    fun `a terminal gets interrupt`() {
        val key = SideKeyChoice.action("com.googlecode.iterm2")

        assertEquals(SideKey("side.interrupt", 8, Modifiers(Modifiers.CONTROL)), key)
    }

    @Test
    fun `an unknown app keeps back`() {
        assertNull(id("com.example.unknown"))
        assertNull(id(null))
    }

    @Test
    fun `the orbit leads with the app key and skips repeated keystrokes`() {
        val undo = SideKey("general.undo", 6, command)
        val copy = SideKey("general.copy", 8, command)
        val orbit = SideKeyChoice.orbit("com.apple.TextEdit", listOf(undo, copy, find, undo), 3)

        assertEquals(listOf("general.undo", "general.copy", "general.find"), orbit.map { it.id })
    }

    @Test
    fun `the orbit for an unknown app starts with back and keeps to the count`() {
        val copy = SideKey("general.copy", 8, command)
        val orbit = SideKeyChoice.orbit("com.example.unknown", listOf(find, copy), 2)

        assertEquals(listOf("side.back", "general.find"), orbit.map { it.id })
    }
}
