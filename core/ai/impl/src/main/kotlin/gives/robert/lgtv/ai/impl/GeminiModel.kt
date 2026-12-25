package gives.robert.lgtv.ai.impl

import android.util.Log
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesIntoSet
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import dev.zacsweers.metro.binding
import gives.robert.lgtv.ai.api.ModelStatus
import io.ktor.client.HttpClient
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlin.time.measureTimedValue

/**
 * Google's Gemini 3.5 Flash-Lite in the cloud ([GeminiApi]): fast (about a second) and knows its
 * films, where a model small enough for a TV box doesn't. Ranked first ([priority]); it can answer
 * when this build has an API key (local.properties `gemini.apiKey`). Only the instruction is sent.
 */
@ContributesIntoSet(AppScope::class, binding = binding<RankedLanguageModel>())
@SingleIn(AppScope::class)
@Inject
class GeminiModel(http: HttpClient) : RankedLanguageModel {

    companion object {
        private const val TAG = "GeminiModel"
    }

    private val api = GeminiApi(apiKey = BuildConfig.GEMINI_API_KEY, http = http)

    override val priority: Int = 100
    override val canAnswer: Boolean get() = BuildConfig.GEMINI_API_KEY.isNotBlank()
    override val displayName: String = "Gemini 3.5 Flash-Lite"
    override val downloadBytes: Long = 0
    override val status: StateFlow<ModelStatus> = MutableStateFlow<ModelStatus>(ModelStatus.Ready).asStateFlow()

    override fun startDownload() = Unit

    override suspend fun unload() = Unit

    override suspend fun answer(instruction: String, maxTokens: Int, temperature: Float): String? {
        val (answer, took) = measureTimedValue { api.generate(instruction, temperature, maxTokens) }
        // The length only: the answer says what was asked about.
        Log.i(TAG, "answered ${answer?.length ?: 0} characters in $took")
        return answer
    }
}
