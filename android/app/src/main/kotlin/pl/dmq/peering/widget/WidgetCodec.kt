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
import pl.dmq.peering.session.hosts.ComputerFrame

/** The text form of the snapshots in SharedPreferences. A value that does not parse reads as an empty snapshot, never a crash on the home screen. */
object WidgetCodec {
    fun encode(snapshot: QuickConnectSnapshot): String = buildJsonObject {
        put("computers", buildJsonArray {
            snapshot.computers.forEach { add(encodeComputer(it)) }
        })
        put("connectedId", snapshot.connectedId)
        put("openIds", strings(snapshot.openIds))
    }.toString()

    fun decodeQuickConnect(text: String?): QuickConnectSnapshot = parse(text) { root ->
        QuickConnectSnapshot(
            computers = root.array("computers").mapNotNull { decodeComputer(it.jsonObject) },
            connectedId = root.string("connectedId"),
            openIds = root.strings("openIds"),
        )
    } ?: QuickConnectSnapshot()

    private fun encodeComputer(computer: KnownComputer) = buildJsonObject {
        put("id", computer.id)
        put("name", computer.name)
        put("lastConnectedAt", computer.lastConnectedAtMillis)
        put("reported", computer.reported?.name)
        put("reportedAt", computer.reportedAtMillis)
        put("frame", computer.frame.name)
    }

    private fun decodeComputer(item: JsonObject): KnownComputer? {
        val id = item.string("id") ?: return null
        return KnownComputer(
            id = id,
            name = item.string("name").orEmpty(),
            lastConnectedAtMillis = item.optionalLong("lastConnectedAt"),
            reported = MacReported.entries.firstOrNull { it.name == item.string("reported") },
            reportedAtMillis = item.optionalLong("reportedAt"),
            frame = ComputerFrame.entries.firstOrNull { it.name == item.string("frame") } ?: ComputerFrame.MacBook,
        )
    }

    private fun strings(values: Set<String>) = buildJsonArray { values.sorted().forEach { add(JsonPrimitive(it)) } }

    fun encode(snapshot: AgentsSnapshot): String = buildJsonObject {
        put("publishedAt", snapshot.publishedAtSeconds)
        put("chats", buildJsonArray {
            snapshot.chats.forEach { chat ->
                add(buildJsonObject {
                    put("id", chat.id)
                    put("hostId", chat.hostId)
                    put("agentId", chat.agentId)
                    put("title", chat.title)
                    put("folder", chat.folder)
                    put("tone", chat.tone.name)
                    put("updatedAt", chat.updatedAtSeconds)
                    put("activity", chat.activity)
                    put("planDone", chat.planDone.toLong())
                    put("planTotal", chat.planTotal.toLong())
                    put("planStepNumber", chat.planStepNumber)
                    put("planStep", chat.planStep)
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
                    agentId = item.string("agentId").orEmpty(),
                    title = item.string("title").orEmpty(),
                    folder = item.string("folder").orEmpty(),
                    tone = tone,
                    updatedAtSeconds = item.long("updatedAt"),
                    activity = item.string("activity"),
                    planDone = item.long("planDone").toInt(),
                    planTotal = item.long("planTotal").toInt(),
                    planStepNumber = item.optionalLong("planStepNumber")?.toInt(),
                    planStep = item.string("planStep"),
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

    private fun JsonObject.optionalLong(key: String): Long? = (this[key] as? JsonPrimitive)?.longOrNull

    private fun JsonObject.long(key: String): Long = optionalLong(key) ?: 0

    private fun JsonObject.strings(key: String): Set<String> = array(key).mapNotNull { it.jsonPrimitive.contentOrNull }.toSet()

    private fun JsonObject.array(key: String): JsonArray = this[key] as? JsonArray ?: JsonArray(emptyList())
}
