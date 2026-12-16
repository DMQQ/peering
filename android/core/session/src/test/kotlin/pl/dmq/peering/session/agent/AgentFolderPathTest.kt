package pl.dmq.peering.session.agent

import java.text.Normalizer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentFolderPathTest {
    @Test
    fun `a late listing of the folder above does not answer the deeper page`() {
        assertFalse(AgentFolderPath.listing("/Users/me/Desktop", requested = "/Users/me/Desktop/app", home = "/Users/me"))
    }

    @Test
    fun `the listing of the requested folder answers it`() {
        assertTrue(AgentFolderPath.listing("/Users/me/Desktop/app", requested = "/Users/me/Desktop/app", home = "/Users/me"))
    }

    @Test
    fun `the home page takes only the home listing`() {
        assertTrue(AgentFolderPath.listing("/Users/me", requested = null, home = "/Users/me"))
        assertFalse(AgentFolderPath.listing("/Users/me/Desktop", requested = null, home = "/Users/me"))
    }

    @Test
    fun `before home is known the home page takes a user folder only`() {
        assertTrue(AgentFolderPath.listing("/Users/me", requested = null, home = null))
        assertFalse(AgentFolderPath.listing("/Users/me/Desktop", requested = null, home = null))
    }

    @Test
    fun `a listing with no path answers nothing`() {
        assertFalse(AgentFolderPath.listing(null, requested = null, home = "/Users/me"))
    }

    @Test
    fun `a trailing slash and the private prefix do not make a reply a stranger`() {
        assertTrue(AgentFolderPath.listing("/tmp/work", requested = "/private/tmp/work", home = "/Users/a"))
        assertTrue(AgentFolderPath.listing("/Users/a/Code", requested = "/Users/a/Code/", home = "/Users/a"))
    }

    @Test
    fun `a decomposed name answers the precomposed one`() {
        val precomposed = "/Users/a/Zażółć"
        val decomposed = Normalizer.normalize(precomposed, Normalizer.Form.NFD)

        assertTrue(AgentFolderPath.listing(decomposed, requested = precomposed, home = "/Users/a"))
    }

    @Test
    fun `a different folder is still a different folder`() {
        assertFalse(AgentFolderPath.listing("/Users/a/Code", requested = "/Users/a/Code2", home = "/Users/a"))
        assertFalse(AgentFolderPath.listing("/privateer", requested = "/private", home = "/Users/a"))
    }

    @Test
    fun `the user folder is found inside a path`() {
        assertEquals("/Users/me", AgentFolderPath.userHome("/Users/me/Desktop"))
        assertNull(AgentFolderPath.userHome("/Users"))
        assertNull(AgentFolderPath.userHome("/tmp/work"))
        assertNull(AgentFolderPath.userHome(null))
    }
}
