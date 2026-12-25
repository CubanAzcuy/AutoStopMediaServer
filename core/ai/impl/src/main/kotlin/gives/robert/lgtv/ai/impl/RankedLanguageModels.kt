package gives.robert.lgtv.ai.impl

import android.util.Log
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesTo
import dev.zacsweers.metro.Provides
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.ai.api.LanguageModel
import gives.robert.lgtv.ai.api.ModelStatus
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlin.coroutines.cancellation.CancellationException

/**
 * One of the models the app can ask, ranked: [RankedLanguageModels] asks the highest [priority]
 * that [canAnswer] first, and the next when it fails. Contribute one into the set:
 * ```
 * @ContributesIntoSet(AppScope::class, binding = binding<RankedLanguageModel>())
 * ```
 */
interface RankedLanguageModel : LanguageModel {
    /** Higher is asked first. */
    val priority: Int

    /** Whether it can answer now (it has its API key, its file is on the box). */
    val canAnswer: Boolean
}

/** The app's [LanguageModel]: every [RankedLanguageModel] it has, best first. */
@ContributesTo(AppScope::class)
interface LanguageModelProviders {
    @Provides
    @SingleIn(AppScope::class)
    fun languageModel(models: Set<RankedLanguageModel>): LanguageModel = RankedLanguageModels(models)
}

/**
 * Asks [models] in [RankedLanguageModel.priority] order: the first that [RankedLanguageModel.canAnswer]
 * answers; if it fails (offline, an error, no or a blank answer, no native library) the next one is asked. The one that downloads
 * (the model on the box) is what [status] follows and what the app downloads.
 */
internal class RankedLanguageModels(models: Set<RankedLanguageModel>) : LanguageModel {

    companion object {
        private const val TAG = "RankedLanguageModels"
    }

    private val ranked: List<RankedLanguageModel> = models.sortedByDescending { model -> model.priority }

    /** The one with a file to download; cloud models have nothing to fetch. */
    private val downloading: RankedLanguageModel? = ranked.firstOrNull { model -> model.downloadBytes > 0 }

    override val displayName: String get() = downloading?.displayName ?: ranked.firstOrNull()?.displayName.orEmpty()
    override val downloadBytes: Long = ranked.sumOf { model -> model.downloadBytes }
    override val status: StateFlow<ModelStatus> = downloading?.status ?: MutableStateFlow<ModelStatus>(ModelStatus.Ready)

    override fun startDownload() = ranked.forEach { model -> model.startDownload() }

    override suspend fun answer(instruction: String, maxTokens: Int, temperature: Float): String? {
        for (model in ranked) {
            if (!model.canAnswer) continue
            try {
                model.answer(instruction, maxTokens, temperature)?.takeIf { answer -> answer.isNotBlank() }?.let { answer -> return answer }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Exception) {
                // Never the request in the log: a cloud model's carries its key.
                Log.w(TAG, "${model.displayName} failed (${failure.javaClass.simpleName}): asking the next")
            } catch (missing: LinkageError) {
                // A native library that isn't there for this box.
                Log.w(TAG, "${model.displayName} can't run (${missing.javaClass.simpleName}): asking the next")
            }
        }
        return null
    }

    override suspend fun unload() = ranked.forEach { model -> model.unload() }
}
