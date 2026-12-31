package pl.dmq.peering.session.storage

import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.ports.SecretStore
import pl.dmq.peering.session.ports.StoredRead

/**
 * One value kept as JSON in one place. A value that is there but cannot be read is never taken for an empty one: while
 * the failure may pass every write is refused, and a damaged value is copied aside before the first write over it.
 * [whenDamaged] says otherwise for the values that must not be replaced, or not be copied.
 */
class StoredSlot<T : Any>(
    private val backing: SlotBacking,
    private val serializer: KSerializer<T>,
    private val json: Json = Json,
    private val whenDamaged: DamagedValue = DamagedValue.KEEP_ASIDE,
) {
    constructor(store: KeyValueStore, key: String, serializer: KSerializer<T>, json: Json = Json) :
        this(SettingBacking(store, key), serializer, json)

    constructor(secrets: SecretStore, key: String, serializer: KSerializer<T>, json: Json = Json, whenDamaged: DamagedValue = DamagedValue.KEEP_ASIDE) :
        this(SealedBacking(secrets, key), serializer, json, whenDamaged)

    sealed interface Loaded<out T> {
        data object Nothing : Loaded<kotlin.Nothing>

        data class Value<T>(val value: T) : Loaded<T>

        /** [permanent] when the value is damaged, false when the store may answer later. */
        data class Unreadable(val permanent: Boolean) : Loaded<kotlin.Nothing>
    }

    fun load(): Loaded<T> = when (val read = backing.read()) {
        StoredRead.Absent -> Loaded.Nothing
        is StoredRead.Unreadable -> Loaded.Unreadable(read.permanent)
        is StoredRead.Found -> try {
            Loaded.Value(json.decodeFromString(serializer, read.bytes.decodeToString()))
        } catch (_: IllegalArgumentException) {
            Loaded.Unreadable(permanent = true)
        }
    }

    /** What is stored, or [fallback] when nothing is or it cannot be read. */
    fun valueOr(fallback: T): T = (load() as? Loaded.Value)?.value ?: fallback

    /** False when nothing was written. */
    @Synchronized
    fun save(value: T): Boolean = write(value, over = load())

    /** Changes what is stored, starting from [fallback] when nothing is stored or it is damaged. Null when nothing was written. */
    @Synchronized
    fun update(fallback: T, change: (T) -> T): T? {
        val loaded = load()
        val next = change((loaded as? Loaded.Value)?.value ?: fallback)
        return next.takeIf { write(it, over = loaded) }
    }

    /** Encodes before anything is touched, so a value that cannot be encoded leaves what is stored as it was. */
    private fun write(value: T, over: Loaded<T>): Boolean {
        val bytes = json.encodeToString(serializer, value).encodeToByteArray()
        if (over is Loaded.Unreadable && !mayReplace(over)) return false
        return backing.write(bytes)
    }

    private fun mayReplace(unreadable: Loaded.Unreadable): Boolean =
        unreadable.permanent && when (whenDamaged) {
            DamagedValue.KEEP_ASIDE -> backing.keepAside()
            DamagedValue.REFUSE -> false
            DamagedValue.DISCARD -> true
        }
}
