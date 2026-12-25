package gives.robert.lgtv.commonsense.impl

import kotlin.math.roundToInt
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.nullable
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonPrimitive

/**
 * A number the actor may send loosely: 4, 4.5 (rounded) or "4". Anything else ("N/A", an object)
 * is no number.
 */
internal object LenientIntSerializer : KSerializer<Int?> {
    private val asInt = Int.serializer().nullable
    override val descriptor: SerialDescriptor = asInt.descriptor

    override fun deserialize(decoder: Decoder): Int? {
        val primitive = (decoder as JsonDecoder).decodeJsonElement() as? JsonPrimitive ?: return null
        return primitive.content.trim().toDoubleOrNull()?.takeIf { number -> number.isFinite() }?.roundToInt()
    }

    override fun serialize(encoder: Encoder, value: Int?) = asInt.serialize(encoder, value)
}
