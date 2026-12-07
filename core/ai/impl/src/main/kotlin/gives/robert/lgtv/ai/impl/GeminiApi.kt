package gives.robert.lgtv.ai.impl

import io.ktor.client.HttpClient
import io.ktor.client.call.body
import io.ktor.client.plugins.timeout
import io.ktor.client.request.header
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.http.ContentType
import io.ktor.http.contentType
import io.ktor.http.isSuccess
import kotlinx.serialization.Serializable

/**
 * The Gemini API's generateContent call, typed: one instruction in, the text of the first answer
 * out, on the app's JSON API client ([http]). [apiKey] goes in a header, never the URL.
 */
internal class GeminiApi(
    private val apiKey: String,
    private val http: HttpClient,
) {

    companion object {
        private const val MODEL = "gemini-3.5-flash-lite"
        private const val ENDPOINT = "https://generativelanguage.googleapis.com/v1beta/models/$MODEL:generateContent"

        /** A short answer comes in about a second; the first call of the day can take ten. */
        private const val REQUEST_TIMEOUT_MS = 20_000L
    }

    /** The answer's text; null when Gemini gave none. Throws on a failed call (an error status, no network). */
    suspend fun generate(instruction: String, temperature: Float, maxTokens: Int): String? {
        val response = http.post(ENDPOINT) {
            timeout { requestTimeoutMillis = REQUEST_TIMEOUT_MS }
            contentType(ContentType.Application.Json)
            header("X-goog-api-key", apiKey)
            setBody(
                GeminiRequest(
                    contents = listOf(GeminiRequest.Content(listOf(GeminiRequest.Part(instruction)))),
                    generationConfig = GeminiRequest.GenerationConfig(temperature.toDouble(), maxTokens),
                ),
            )
        }
        check(response.status.isSuccess()) { "Gemini said ${response.status.value}" }
        return response.body<GeminiResponse>()
            .candidates.firstOrNull()
            ?.content?.parts
            ?.joinToString("") { part -> part.text.orEmpty() }
            ?.trim()
            ?.takeIf { text -> text.isNotEmpty() }
    }
}

@Serializable
internal data class GeminiRequest(val contents: List<Content>, val generationConfig: GenerationConfig) {
    @Serializable
    data class Content(val parts: List<Part>)

    @Serializable
    data class Part(val text: String)

    @Serializable
    data class GenerationConfig(val temperature: Double, val maxOutputTokens: Int)
}

@Serializable
internal data class GeminiResponse(val candidates: List<Candidate> = emptyList()) {
    @Serializable
    data class Candidate(val content: Content? = null)

    @Serializable
    data class Content(val parts: List<Part> = emptyList())

    @Serializable
    data class Part(val text: String? = null)
}
