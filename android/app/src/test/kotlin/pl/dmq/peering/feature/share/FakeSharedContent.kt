package pl.dmq.peering.feature.share

import java.io.ByteArrayInputStream
import java.io.IOException
import java.io.InputStream

/** Documents a test hands over by address; an address in [revoked] is one whose sender took the grant back. */
internal class FakeSharedContent(
    private val documents: Map<String, ByteArray> = emptyMap(),
    private val names: Map<String, String> = emptyMap(),
    private val revoked: Set<String> = emptySet(),
) : SharedContent {
    override fun nameOf(address: String): String? = names[address]

    override fun open(address: String): InputStream {
        if (address in revoked) throw SecurityException("the grant is gone")
        val bytes = documents[address] ?: throw IOException("no such document")
        return ByteArrayInputStream(bytes)
    }
}
