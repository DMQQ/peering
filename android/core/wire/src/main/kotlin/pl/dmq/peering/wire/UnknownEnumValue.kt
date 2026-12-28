package pl.dmq.peering.wire

import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.nullable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.CompositeDecoder
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonPrimitive

/**
 * The value of [enum] that [element] names, or null for a name this build does not have, which a newer host may send.
 * Anything that is not a name is decoded as usual, so a value of the wrong type still fails.
 */
@OptIn(ExperimentalSerializationApi::class)
private fun <T : Enum<T>> knownValue(enum: KSerializer<T>, element: JsonElement): T? {
    val name = (element as? JsonPrimitive)?.takeIf { it.isString }?.content
    if (name != null && enum.descriptor.getElementIndex(name) == CompositeDecoder.UNKNOWN_NAME) return null
    return WireJson.decodeFromJsonElement(enum, element)
}

/**
 * A required enum field. A name this build does not have reads as [fallback] when the enum has a value that already
 * means "something else", and otherwise costs the message as an unknown case does.
 */
internal abstract class RequiredEnumSerializer<T : Enum<T>>(
    private val enum: KSerializer<T>,
    private val fallback: T? = null,
) : KSerializer<T> {
    override val descriptor: SerialDescriptor = enum.descriptor

    override fun serialize(encoder: Encoder, value: T) = enum.serialize(encoder, value)

    override fun deserialize(decoder: Decoder): T {
        val element = decoder.decodeSerializableValue(JsonElement.serializer())
        return knownValue(enum, element) ?: fallback ?: throw SwiftEnumException("unknown value $element")
    }
}

/** An optional enum field: a name this build does not have reads as absent, and the rest of the message is kept. */
internal abstract class OptionalEnumSerializer<T : Enum<T>>(private val enum: KSerializer<T>) : KSerializer<T?> {
    private val nullable = enum.nullable

    override val descriptor: SerialDescriptor = nullable.descriptor

    override fun serialize(encoder: Encoder, value: T?) = nullable.serialize(encoder, value)

    override fun deserialize(decoder: Decoder): T? {
        val element = decoder.decodeSerializableValue(JsonElement.serializer())
        return if (element is JsonNull) null else knownValue(enum, element)
    }
}

/** A list of enum values: a name this build does not have is left out, and the rest are kept. */
internal abstract class EnumListSerializer<T : Enum<T>>(private val enum: KSerializer<T>) : KSerializer<List<T>> {
    private val whole = ListSerializer(enum)

    override val descriptor: SerialDescriptor = whole.descriptor

    override fun serialize(encoder: Encoder, value: List<T>) = whole.serialize(encoder, value)

    override fun deserialize(decoder: Decoder): List<T> =
        decoder.decodeSerializableValue(JsonArray.serializer()).mapNotNull { knownValue(enum, it) }
}

internal object AgentSessionStateSerializer : RequiredEnumSerializer<AgentSessionState>(AgentSessionState.serializer())

internal object CaptureSourceKindSerializer : RequiredEnumSerializer<CaptureSourceKind>(CaptureSourceKind.serializer())

internal object AgentPlanStepStatusSerializer :
    RequiredEnumSerializer<AgentPlanStepStatus>(AgentPlanStepStatus.serializer(), fallback = AgentPlanStepStatus.PENDING)

internal object PreviewFailureSerializer :
    RequiredEnumSerializer<PreviewFailure>(PreviewFailure.serializer(), fallback = PreviewFailure.FAILED)

internal object AgentPermissionModeSerializer : OptionalEnumSerializer<AgentPermissionMode>(AgentPermissionMode.serializer())

internal object AgentPermissionModesSerializer : EnumListSerializer<AgentPermissionMode>(AgentPermissionMode.serializer())
