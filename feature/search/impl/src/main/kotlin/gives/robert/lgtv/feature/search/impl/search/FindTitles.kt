package gives.robert.lgtv.feature.search.impl.search

import android.util.Log
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.ai.api.LanguageModel
import gives.robert.lgtv.ai.api.ModelStatus
import gives.robert.lgtv.coroutines.AppDispatchers
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.contentOrNull
import gives.robert.lgtv.sdk.api.library.MediaItem
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.FlowCollector
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn

/** What to search for: typing (quietly), a press of search, or a description that was said. */
sealed interface SearchRequest {
    data class Typed(val text: String) : SearchRequest
    data class Pressed(val text: String) : SearchRequest
    data class Spoken(val description: String) : SearchRequest
}

/** Where the search is. [heard]: the spoken description it's about, if it was one. */
sealed interface SearchPhase {
    val heard: String? get() = null

    /** The spoken words were searched as they are; the model should be asked once it has arrived. */
    val askModelLater: Boolean get() = false

    data object Nothing : SearchPhase

    /** The model is working out which titles were meant. */
    data class Thinking(override val heard: String) : SearchPhase
    data class Searching(val words: String, override val heard: String?) : SearchPhase
    data class Failed(val message: String, override val heard: String?, override val askModelLater: Boolean) : SearchPhase

    /** [items], for [words] (null: the best matches of several [guesses]). */
    data class Found(
        val words: String?,
        override val heard: String?,
        val guesses: List<TitleGuess>,
        val items: List<MediaItem>,
        override val askModelLater: Boolean = false,
    ) : SearchPhase
}

/**
 * Runs one [SearchRequest], telling each [SearchPhase] on the way. What was said is a description,
 * not a title: the [model] names its likeliest titles first, and the server is searched for each.
 * Without a model to ask (the box's not downloaded yet), the words are searched as they are.
 */
@Inject
class FindTitles(
    private val library: LibraryRepository,
    private val model: LanguageModel,
    private val dispatchers: AppDispatchers,
) {

    companion object {
        private const val TAG = "FindTitles"

        /** Longest model answer: [MAX_GUESSES] lines of title and year. */
        private const val GUESS_TOKENS = 90
    }

    operator fun invoke(request: SearchRequest): Flow<SearchPhase> = flow {
        when (request) {
            // Quietly: what's on screen stays until the new results come.
            is SearchRequest.Typed -> emit(search(request.text))
            is SearchRequest.Pressed -> {
                emit(SearchPhase.Searching(request.text, heard = null))
                emit(search(request.text))
            }
            is SearchRequest.Spoken -> searchDescription(request.description)
        }
    }.flowOn(dispatchers.default)

    private suspend fun FlowCollector<SearchPhase>.searchDescription(description: String) {
        emit(SearchPhase.Thinking(description))
        val answer = model.answer(titlePrompt(description), maxTokens = GUESS_TOKENS)
        val guesses = answer?.let(::parseTitleGuesses).orEmpty()
        // No model could answer (offline before the box's model is downloaded): get it, and ask again then.
        val later = answer == null && (model.status.value == ModelStatus.NotDownloaded || model.status.value is ModelStatus.Downloading)
        if (later) model.startDownload()
        if (guesses.isNotEmpty()) {
            emit(SearchPhase.Searching(guesses.first().title, description))
            val matches = bestMatches(guesses)
            if (matches.isNotEmpty()) return emit(SearchPhase.Found(words = null, description, guesses, matches))
        }
        // No titles named, or none of them found: the description as it was said.
        emit(SearchPhase.Searching(description, description))
        emit(search(description, heard = description, guesses = guesses, askModelLater = later))
    }

    /**
     * Searches every guess at once and merges what they find, in the guesses' order (the model's
     * likeliest first), each title once; a guess's own year comes first among its results.
     */
    private suspend fun bestMatches(guesses: List<TitleGuess>): List<MediaItem> = coroutineScope {
        guesses.map { guess -> async { guess to library.search(guess.title) } }.awaitAll()
            .flatMap { (guess, result) -> result.contentOrNull().orEmpty().sortedByDescending { item -> guess.year != null && item.year == guess.year } }
            .distinctBy { item -> item.id }
    }

    private suspend fun search(
        words: String,
        heard: String? = null,
        guesses: List<TitleGuess> = emptyList(),
        askModelLater: Boolean = false,
    ): SearchPhase = when (val result = library.search(words)) {
        is ApiResult.Content -> SearchPhase.Found(words, heard, guesses, result.value, askModelLater)
        is ApiResult.Error -> {
            Log.w(TAG, "search failed: ${result.type}")
            SearchPhase.Failed(result.type.message, heard, askModelLater)
        }
    }
}
