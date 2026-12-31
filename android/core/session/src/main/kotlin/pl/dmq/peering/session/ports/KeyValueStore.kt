package pl.dmq.peering.session.ports

/** A small text store for values the session layer keeps across launches. */
interface KeyValueStore {
    fun read(key: String): String?

    fun write(key: String, value: String)

    /** Reads as nothing stored afterwards; a store that cannot take a key away keeps it empty. */
    fun remove(key: String) = write(key, "")
}
