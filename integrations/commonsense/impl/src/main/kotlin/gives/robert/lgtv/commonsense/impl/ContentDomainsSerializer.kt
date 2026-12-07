package gives.robert.lgtv.commonsense.impl

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.intOrNull

/**
 * The actor's content_domains: an object of 0–5 levels, though it sends it as a string holding
 * that JSON ("{\"violence\":3,…}"). Takes either; levels that aren't numbers are left out.
 */
internal object ContentDomainsSerializer : KSerializer<Map<String, Int>> {
    private val asMap = MapSerializer(String.serializer(), Int.serializer())
    override val descriptor: SerialDescriptor = asMap.descriptor

    override fun deserialize(decoder: Decoder): Map<String, Int> {
        val element = (decoder as JsonDecoder).decodeJsonElement()
        return levelsOf(element)
    }

    private fun levelsOf(element: JsonElement): Map<String, Int> = when {
        element is JsonObject -> element.mapNotNull { (area, level) -> (level as? JsonPrimitive)?.intOrNull?.let { area to it } }.toMap()
        element is JsonPrimitive && element.isString ->
            runCatching { levelsOf(Json.parseToJsonElement(element.content)) }.getOrDefault(emptyMap())
        else -> emptyMap()
    }

    override fun serialize(encoder: Encoder, value: Map<String, Int>) = asMap.serialize(encoder, value)
}
