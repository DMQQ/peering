package pl.dmq.peering.quic

import java.io.ByteArrayInputStream
import java.security.cert.CertificateFactory
import java.security.interfaces.ECPublicKey

/** The pin value inside a certificate: the 65 byte uncompressed P-256 point, the same bytes whichever transport showed it. */
internal object PublicKeys {
    fun pointOf(certificate: ByteArray): ByteArray? {
        val key = runCatching { CertificateFactory.getInstance("X.509").generateCertificate(ByteArrayInputStream(certificate)).publicKey }
            .getOrNull() as? ECPublicKey ?: return null
        val x = fixed(key.w.affineX.toByteArray())
        val y = fixed(key.w.affineY.toByteArray())
        if (x == null || y == null) return null
        return byteArrayOf(0x04) + x + y
    }

    /** A big integer's two's complement bytes, cut or padded to the curve's 32. */
    private fun fixed(bytes: ByteArray): ByteArray? {
        val trimmed = if (bytes.size > COORDINATE && bytes[0].toInt() == 0) bytes.copyOfRange(1, bytes.size) else bytes
        if (trimmed.size > COORDINATE) return null
        return ByteArray(COORDINATE - trimmed.size) + trimmed
    }

    private const val COORDINATE = 32
}
