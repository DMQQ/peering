package pl.dmq.peering.quic

/** Signs with a key this process cannot read: the Android Keystore's. Called by the native side during the TLS handshake. */
fun interface KeystoreSigner {
    /** ECDSA over SHA-256 of [message], DER encoded; null when signing failed, which fails the handshake. */
    fun sign(message: ByteArray): ByteArray?
}

/**
 * The native QUIC connection, by handle. Every call for one handle must come from one thread; [QuicLink] is that thread. The
 * names are bound by `android/quic/src/lib.rs`.
 */
internal object QuicNative {
    init {
        System.loadLibrary("peering_quic_jni")
    }

    external fun createClient(certificate: ByteArray, signer: KeystoreSigner, local: String, peer: String): Long
    external fun createServer(certificate: ByteArray, pkcs8: ByteArray, local: String, peer: String): Long
    external fun free(handle: Long)
    external fun receive(handle: Long, packet: ByteArray, length: Int, from: String, to: String): Boolean
    external fun pollSend(handle: Long, out: ByteArray): Int
    external fun sendDestination(handle: Long): String
    external fun timeoutNanos(handle: Long): Long
    external fun onTimeout(handle: Long)
    external fun sendFrame(handle: Long, kind: Int, payload: ByteArray): Boolean
    external fun keepAlive(handle: Long)

    /** Until this is called a stream that declares a frame over 64 KiB is refused on its header; a link that was dialled starts so. */
    external fun liftFrameLimit(handle: Long)

    /** The next frame, as its kind and then its payload; null when there is none. */
    external fun takeFrame(handle: Long): ByteArray?
    external fun isEstablished(handle: Long): Boolean
    external fun isEnded(handle: Long): Boolean
    external fun peerCertificate(handle: Long): ByteArray?
    external fun close(handle: Long, reason: String)
    external fun closeReason(handle: Long): String?
    external fun pathSample(handle: Long): LongArray?

    /** Where the path in use leads; null before it has been measured. */
    external fun pathPeer(handle: Long): String?
    external fun migrateSource(handle: Long, local: String): Boolean
    external fun isPathValidated(handle: Long, local: String, peer: String): Boolean
    external fun probePath(handle: Long, local: String, peer: String): Boolean
    external fun migrate(handle: Long, local: String, peer: String): Boolean

    /** One `change peer` line for each path change since the last call. */
    external fun pathEvents(handle: Long): String
    external fun spareIds(handle: Long): Int
    external fun unsentBytes(handle: Long): Long

    /** `[certificate, PKCS8 key]`, for tests only. */
    external fun selfSignedIdentity(name: String): Array<ByteArray>
}
