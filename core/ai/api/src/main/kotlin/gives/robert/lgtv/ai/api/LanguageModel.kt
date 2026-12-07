package gives.robert.lgtv.ai.api

import kotlinx.coroutines.flow.StateFlow

/** Where the model is. A cloud model ([GeminiModel]) is always [Ready]. */
sealed interface ModelStatus {
    /** Not on the box yet: [LanguageModel.startDownload] it first. */
    data object NotDownloaded : ModelStatus

    /** Downloading: [fraction] done, 0–1. */
    data class Downloading(val fraction: Float) : ModelStatus

    /** On the box; it loads on the first answer. */
    data object Downloaded : ModelStatus

    /** Loaded and answering. */
    data object Ready : ModelStatus

    data class Failed(val reason: String) : ModelStatus
}

/**
 * A language model that answers one instruction at a time (no chat history). The app's is
 * [RankedLanguageModels]: [GeminiModel] in the cloud first, [GemmaModel] on the box when it can't.
 * ```
 * model.startDownload()   // no-op for the cloud model, or once it's on the box
 * val titles = model.answer("Name the movie about a hacker who learns reality is a simulation.")
 * ```
 */
interface LanguageModel {
    /** Its name, for the screen ("Gemini 3.5 Flash-Lite", "Gemma 3 1B"). */
    val displayName: String

    /** How much it downloads before it can answer (0 for a cloud model). */
    val downloadBytes: Long

    val status: StateFlow<ModelStatus>

    /**
     * Starts downloading it if it isn't on the box and isn't already downloading; [status] shows
     * the progress. It runs in the model's own scope, so it carries on when the screen that
     * started it closes. Nothing to do for a cloud model.
     */
    fun startDownload()

    /**
     * The model's answer to [instruction] (one user turn), at most [maxTokens] long. [temperature]
     * 0 always picks the likeliest words (steadiest for facts). Null when it can't answer (not
     * downloaded, offline, a failed request).
     */
    suspend fun answer(instruction: String, maxTokens: Int = 64, temperature: Float = 0f): String?

    /** Frees a loaded model's memory (it loads again on the next answer). */
    suspend fun unload()
}
