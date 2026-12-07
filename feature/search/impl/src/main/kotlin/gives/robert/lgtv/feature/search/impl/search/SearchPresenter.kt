package gives.robert.lgtv.feature.search.impl.search

import android.util.Log
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.ai.api.LanguageModel
import gives.robert.lgtv.ai.api.ModelStatus
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.sdk.session.SearchQuery
import gives.robert.lgtv.sdk.session.SearchSubmission
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.shelf.InteractiveMediaItem
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.filterNotNull
import kotlin.math.roundToInt

/**
 * Searches the server as the user types (after a short pause), or when they press search. What
 * they say into the mic is a description, not a title: the [LanguageModel] (Gemini, or the model
 * on the box) names its likeliest titles first, and the server is searched for each. Without a
 * model to ask (the box's not downloaded yet), the spoken words are searched as they are.
 */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(SearchPresenter::class)
@Inject
class SearchPresenter(
    private val library: LibraryRepository,
    private val query: SearchQuery,
    private val model: LanguageModel,
) : StatefulPresenter<SharedEvents, SearchState, SearchPresenter.Internal>(Internal()) {

    companion object {
        private const val TAG = "SearchPresenter"

        /** The heading for a spoken search's results (they come from several guesses). */
        private const val BEST_MATCHES = "Best matches"

        /** How long typing has to pause before it searches. */
        private const val TYPING_PAUSE_MS = 400L

        /** Longest model answer: [MAX_GUESSES] lines of title and year. */
        private const val GUESS_TOKENS = 90
    }

    /** What the model is doing, while it's working. */
    enum class Busy { Thinking, Searching }

    /**
     * [searched]: what the server was last asked (null: nothing yet). [heard]: the spoken
     * description it came from, if any, and [guesses]: the titles the model named for it.
     * [results]: what was found. [modelStatus]: the model's.
     */
    data class Internal(
        val searched: String? = null,
        val heard: String? = null,
        val guesses: List<TitleGuess> = emptyList(),
        val results: List<MediaItem> = emptyList(),
        /** Working on a pressed or spoken search ([busyWords]: what's being searched for). Typing searches quietly. */
        val busy: Busy? = null,
        val busyWords: String? = null,
        val error: String? = null,
        val modelStatus: ModelStatus = ModelStatus.NotDownloaded,
        /** A spoken search made before the model was there: asked again once it is. */
        val waitingForModel: String? = null,
    )

    /** A result's click, made once. */
    private val onMediaClick: (MediaItem) -> Unit = { sink(SharedEvents.MediaSelected(it)) }

    private enum class Work { Typing, Submissions, ModelStatus, Search }

    // ── Start ──────────────────────────────────────────────────────────────────────────────────────

    /** Every time the tab shows: follow the field, the search presses and the model. */
    @OptIn(FlowPreview::class)
    override suspend fun PresenterScope<Internal>.onStart() {
        launch(Work.Typing) {
            query.text.debounce(TYPING_PAUSE_MS).collect { text ->
                // Spoken text goes through the model (below), not straight to the server.
                if (text.isNotBlank() && text != internalState.heard && text != internalState.searched) launch(Work.Search) { search(text, quietly = true) }
            }
        }
        launch(Work.Submissions) {
            query.submitted.filterNotNull().collect { submission -> launch(Work.Search) { submit(submission) } }
        }
        launch(Work.ModelStatus) {
            model.status.collect { status ->
                updateInternal { copy(modelStatus = status) }
                // The model just arrived: the spoken search that waited for it goes through it now.
                val waiting = internalState.waitingForModel
                if (waiting != null && status == ModelStatus.Downloaded) {
                    updateInternal { copy(waitingForModel = null) }
                    launch(Work.Search) { searchDescription(waiting) }
                }
            }
        }
    }

    // ── Work ───────────────────────────────────────────────────────────────────────────────────────

    private suspend fun PresenterScope<Internal>.submit(submission: SearchSubmission) {
        when {
            submission.spoken -> searchDescription(submission.text)
            // Already searched while typing: its results are on screen.
            submission.text == internalState.searched && internalState.busy == null -> Unit
            else -> search(submission.text)
        }
    }

    /** What was said: the model names its likeliest titles, then the server is searched for each. */
    private suspend fun PresenterScope<Internal>.searchDescription(description: String) {
        updateInternal { copy(heard = description, guesses = emptyList(), busy = Busy.Thinking, busyWords = description, error = null) }
        val answer = model.answer(titlePrompt(description), maxTokens = GUESS_TOKENS)
        if (answer == null) {
            // No model could answer (offline before the box's model is downloaded): search the
            // words as they are, and ask again once the model's here.
            if (model.status.value == ModelStatus.NotDownloaded || model.status.value is ModelStatus.Downloading) {
                updateInternal { copy(waitingForModel = description) }
                model.startDownload()
            }
            return search(description, heard = description)
        }
        val guesses = parseTitleGuesses(answer)
        if (guesses.isEmpty()) return search(description, heard = description)
        searchGuesses(guesses, description)
    }

    /**
     * Searches every guess at once and merges what they find, in the guesses' order (the model's
     * likeliest first), each title once; a guess's own year comes first among its results. If
     * none of them finds anything, the description is searched as it was said.
     */
    private suspend fun PresenterScope<Internal>.searchGuesses(guesses: List<TitleGuess>, description: String) {
        updateInternal { copy(heard = description, guesses = guesses, busy = Busy.Searching, busyWords = guesses.first().title, error = null) }
        val found = coroutineScope {
            guesses.map { guess -> async { guess to library.search(guess.title) } }.awaitAll()
        }
        val merged = found.flatMap { (guess, result) ->
            (result as? ApiResult.Content)?.value.orEmpty().sortedByDescending { item -> guess.year != null && item.year == guess.year }
        }.distinctBy { item -> item.id }
        if (merged.isEmpty()) return search(description, heard = description)
        updateInternal { copy(searched = BEST_MATCHES, results = merged, busy = null) }
    }

    /**
     * Asks the server for [words] ([heard]: the spoken description they are, when they're that).
     * [quietly] (while typing): no working view; what's on screen stays until the new results come.
     */
    private suspend fun PresenterScope<Internal>.search(words: String, heard: String? = null, quietly: Boolean = false) {
        if (!quietly) updateInternal { copy(busy = Busy.Searching, busyWords = words, error = null) }
        when (val result = library.search(words)) {
            is ApiResult.Content -> updateInternal {
                copy(searched = words, heard = heard, guesses = if (heard != null) guesses else emptyList(), results = result.value, busy = null, error = null)
            }
            is ApiResult.Error -> {
                Log.w(TAG, "search failed: ${result.type}")
                updateInternal { copy(searched = words, results = emptyList(), busy = null, error = result.type.message) }
            }
        }
    }

    // ── Events in ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: SharedEvents) {
        when (event) {
            is SharedEvents.MediaSelected -> open(event.media)
            is SearchEvent -> Unit
        }
    }

    /** A movie or show opens its page; an episode (or another video) plays. */
    private fun PresenterScope<Internal>.open(media: MediaItem) {
        when (media.type) {
            ItemType.MOVIE, ItemType.SERIES -> navigator.push(MovieDetails(media.id))
            ItemType.EPISODE, ItemType.VIDEO -> navigator.push(
                Player(media.id, versionId = null, audioId = null, subtitleId = null, startMs = media.userData.resumePosition?.inWholeMilliseconds ?: 0),
            )
        }
    }

    // ── Internal state out ─────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState() = SearchState(
        working = busy?.let { work -> workingTextOf(work, busyWords) },
        error = error.takeIf { busy == null },
        results = searched?.takeIf { busy == null && error == null }?.let { shown ->
            SearchResults(
                heading = if (shown == BEST_MATCHES) shown else "Results for $shown",
                heard = heard?.let { spoken -> "You said: “$spoken”" },
                guesses = guesses.takeIf { it.isNotEmpty() }?.joinToString(prefix = "Looked for: ", separator = " · "),
                nothingFound = "Nothing found for ${heard ?: shown}",
                items = results.map { item -> InteractiveMediaItem.of(item) { onMediaClick(item) } },
            )
        },
        modelNote = modelNoteOf(modelStatus),
    )

    /** What the working view says: thinking about what was said, or searching for a title. */
    private fun workingTextOf(work: Busy, words: String?): String = when (work) {
        Busy.Thinking -> "Working out what you meant…"
        Busy.Searching -> if (words != null) "Searching for “$words”…" else "Searching…"
    }

    /** A line about the model when it's not simply ready: downloading, or failed. */
    private fun modelNoteOf(status: ModelStatus): String? = when (status) {
        is ModelStatus.Downloading ->
            "Getting ${model.displayName} ready for spoken searches: ${(status.fraction * 100).roundToInt()}%"
        is ModelStatus.Failed -> "Spoken searches use your words as they are (${status.reason})"
        else -> null
    }
}
