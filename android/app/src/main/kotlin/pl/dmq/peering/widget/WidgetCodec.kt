package pl.dmq.peering.widget

import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put

/** The text form of the snapshots in SharedPreferences. A value that does not parse reads as an empty snapshot, never a crash on the home screen. */
object WidgetCodec {
    fun encode(snapshot: QuickConnectSnapshot): String = buildJsonObject {
        put("computers", buildJsonArray {
            snapshot.computers.forEach { add(buildJsonObject { put("id", it.id); put("name", it.name) }) }
        })
        put("connectedId", snapshot.connectedId)
        put("onlineIds", buildJsonArray { snapshot.onlineIds.sorted().forEach { add(JsonPrimitive(it)) } })
    }.toString()

    fun decodeQuickConnect(text: String?): QuickConnectSnapshot = parse(text) { root ->
        QuickConnectSnapshot(
            computers = root.array("computers").mapNotNull { element ->
                val item = element.jsonObject
                val id = item.string("id") ?: return@mapNotNull null
                KnownComputer(id, item.string("name").orEmpty())
            },
            connectedId = root.string("connectedId"),
            onlineIds = root.array("onlineIds").mapNotNull { it.jsonPrimitive.contentOrNull }.toSet(),
        )
    } ?: QuickConnectSnapshot()

    fun encode(snapshot: AgentsSnapshot): String = buildJsonObject {
        put("publishedAt", snapshot.publishedAtSeconds)
        put("chats", buildJsonArray {
            snapshot.chats.forEach { chat ->
                add(buildJsonObject {
                    put("id", chat.id)
                    put("hostId", chat.hostId)
                    put("title", chat.title)
                    put("folder", chat.folder)
                    put("tone", chat.tone.name)
                    put("updatedAt", chat.updatedAtSeconds)
                    put("activity", chat.activity)
                    put("planDone", chat.planDone.toLong())
                    put("planTotal", chat.planTotal.toLong())
                })
            }
        })
    }.toString()

    fun decodeAgents(text: String?): AgentsSnapshot = parse(text) { root ->
        AgentsSnapshot(
            chats = root.array("chats").mapNotNull { element ->
                val item = element.jsonObject
                val id = item.string("id") ?: return@mapNotNull null
                val tone = AgentChatTone.entries.firstOrNull { it.name == item.string("tone") } ?: return@mapNotNull null
                AgentChatEntry(
                    id = id,
                    hostId = item.string("hostId"),
                    title = item.string("title").orEmpty(),
                    folder = item.string("folder").orEmpty(),
                    tone = tone,
                    updatedAtSeconds = item.long("updatedAt"),
                    activity = item.string("activity"),
                    planDone = item.long("planDone").toInt(),
                    planTotal = item.long("planTotal").toInt(),
                )
            },
            publishedAtSeconds = root.long("publishedAt"),
        )
    } ?: AgentsSnapshot()

    fun encode(snapshot: RoutinesSnapshot): String = buildJsonObject {
        put("routines", buildJsonArray {
            snapshot.routines.forEach { routine ->
                add(buildJsonObject {
                    put("id", routine.id)
                    put("name", routine.name)
                    put("tone", routine.tone.name)
                    put("nextRunAt", routine.nextRunAtMillis)
                    put("isEnabled", routine.isEnabled)
                })
            }
        })
    }.toString()

    fun decodeRoutines(text: String?): RoutinesSnapshot = parse(text) { root ->
        RoutinesSnapshot(
            root.array("routines").mapNotNull { element ->
                val item = element.jsonObject
                val id = item.string("id") ?: return@mapNotNull null
                val tone = RoutineTone.entries.firstOrNull { it.name == item.string("tone") } ?: return@mapNotNull null
                RoutineEntry(
                    id = id,
                    name = item.string("name").orEmpty(),
                    tone = tone,
                    nextRunAtMillis = (item["nextRunAt"] as? JsonPrimitive)?.longOrNull,
                    isEnabled = (item["isEnabled"] as? JsonPrimitive)?.booleanOrNull ?: true,
                )
            },
        )
    } ?: RoutinesSnapshot()

    private fun <T> parse(text: String?, read: (JsonObject) -> T): T? {
        if (text.isNullOrBlank()) return null
        return try {
            read(Json.parseToJsonElement(text).jsonObject)
        } catch (_: SerializationException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        }
    }

    private fun JsonObject.string(key: String): String? = (this[key] as? JsonPrimitive)?.takeUnless { it is JsonNull }?.contentOrNull

    private fun JsonObject.long(key: String): Long = (this[key] as? JsonPrimitive)?.longOrNull ?: 0

    private fun JsonObject.array(key: String): JsonArray = this[key] as? JsonArray ?: JsonArray(emptyList())
}
