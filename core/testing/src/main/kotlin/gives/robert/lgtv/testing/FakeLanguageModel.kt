package gives.robert.lgtv.testing

import gives.robert.lgtv.ai.api.LanguageModel
import gives.robert.lgtv.ai.api.ModelStatus
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * The one [LanguageModel] for tests: answers every instruction with [reply], once its [status]
 * says it's downloaded (null before, or when [reply] is null). [instructions] records what it was asked; [downloads] how often a download started.
 */
class FakeLanguageModel(
    private val reply: String? = null,
    initialStatus: ModelStatus = if (reply != null) ModelStatus.Ready else ModelStatus.NotDownloaded,
) : LanguageModel {
    override val displayName = "Gemma 3 1B"
    override val downloadBytes = 721_918_720L
    override val status = MutableStateFlow(initialStatus)
    val instructions = mutableListOf<String>()
    var downloads = 0

    override fun startDownload() {
        downloads++
    }

    override suspend fun answer(instruction: String, maxTokens: Int, temperature: Float): String? {
        instructions += instruction
        // Like the model on the box: no answer until it's downloaded.
        return reply.takeIf { status.value == ModelStatus.Ready || status.value == ModelStatus.Downloaded }
    }

    override suspend fun unload() = Unit
}
