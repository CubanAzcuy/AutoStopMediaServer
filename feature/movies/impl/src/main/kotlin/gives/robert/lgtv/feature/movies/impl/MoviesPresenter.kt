package gives.robert.lgtv.feature.movies.impl

import android.util.Log
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.boardAccent
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.shelf.FactsStyle
import gives.robert.lgtv.ui.shelf.InteractiveMediaItem
import gives.robert.lgtv.ui.shelf.LetterIndex
import gives.robert.lgtv.ui.shelf.letterIndexOf

/** Loads every movie (the server's whole collection, A–Z), like Home loads its shelves. */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(MoviesPresenter::class)
@Inject
class MoviesPresenter(
    private val library: LibraryRepository,
    /** Who's signed in, where. */
    private val active: AccountSession,
    private val phrases: LoadingPhrases,
) : StatefulPresenter<SharedEvents, MoviesState, MoviesPresenter.Internal>(Internal()) {

    companion object {
        private const val TAG = "MoviesPresenter"
    }

    /** The collection once loaded (null before), where each letter starts in it, or why it couldn't load. */
    data class Internal(
        val items: List<MediaItem>? = null,
        val letters: LetterIndex = emptyMap(),
        val error: String? = null,
    )

    /** A spine's click, made once (a new lambda per state would make every spine look changed). */
    private val onMediaClick: (MediaItem) -> Unit = { sink(SharedEvents.MediaSelected(it)) }

    /** Background work, by key. */
    private enum class Work { Load }

    override suspend fun PresenterScope<Internal>.onStart() {
        // First time only: coming back to this tab keeps what it loaded.
        launchOnce(Work.Load) { load() }
    }

    /** The whole collection. A 401 has already ended the session by the time this sees it. */
    private suspend fun PresenterScope<Internal>.load() {
        val result = library.fetchAll(LibraryType.MOVIES)
        if (result is ApiResult.Error) Log.w(
            TAG,
            "fetchAll failed: ${result.type}",
            (result.type as? ApiError.Unknown)?.cause
        )
        updateInternal {
            when (result) {
                is ApiResult.Content -> copy(
                    items = result.value,
                    letters = letterIndexOf(result.value.map { item -> item.sortName }),
                    error = null
                )

                is ApiResult.Error -> copy(error = result.type.message)
            }
        }
    }


    override suspend fun PresenterScope<Internal>.onEvent(event: SharedEvents) {
        when (event) {
            // Shared: a movie opens its details page (inside Main).
            is SharedEvents.MediaSelected -> navigator.push(MovieDetails(event.media.id))
            // The tab's own: none yet.
            is MoviesEvent -> Unit
        }
    }

    override fun Internal.toUiState() = MoviesState(
        loadingMessage = phrases.message(Destination.Movies, active.kind.boardAccent())
            .takeIf { items == null && error == null },
        error = error,
        items = items?.map { it.interactive() },
        letters = letters,
    )

    /** This item with its click: sends [SharedEvents.MediaSelected] for it. */
    private fun MediaItem.interactive() =
        InteractiveMediaItem.of(this, FactsStyle.Badges) { onMediaClick(this) }
}
