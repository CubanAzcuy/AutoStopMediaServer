package gives.robert.lgtv.feature.search.impl.gridsearch

import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.feature.main.api.timeUpEnding
import gives.robert.lgtv.feature.main.api.timeUpMessage
import gives.robert.lgtv.ui.glass.TimeUpNotice
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.contentOrNull
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.shelf.lengthLeft
import gives.robert.lgtv.ui.shelf.posterTileOf
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlin.time.Duration.Companion.milliseconds

/**
 * The grid look's search: as you type (after a short pause), what matches, as posters: movies and
 * episodes as they are, a show as its episodes (so OK always plays). Only what can play now (the
 * age limit and, timed, the time left, as everywhere). OK plays it in place of this screen, so
 * when it's done (or Back) it's the grid again.
 */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(GridSearchPresenter::class)
@Inject
class GridSearchPresenter(
    private val library: LibraryRepository,
    /** A timed account's time: only what fits is shown. */
    private val clock: WatchClock,
) : StatefulPresenter<GridSearchEvent, GridSearchState, GridSearchPresenter.Internal>(Internal()) {

    companion object {
        /** Typing pauses this long before it searches. */
        private val PAUSE = 400.milliseconds

        /** Shortest search. */
        private const val MIN_LENGTH = 2

        /** Most tiles shown (a long-running show has hundreds of episodes). */
        private const val MOST = 100
    }

    data class Internal(
        val query: String = "",
        val searching: Boolean = false,
        /** What matched the last search; null before one. */
        val results: List<MediaItem>? = null,
        val error: String? = null,
        /** Why a timed account's time is up; null while it isn't. */
        val timeUp: EndReason? = null,
    )

    private enum class Work { Search, Session }

    private val onQueryChange: (String) -> Unit = { query -> sink(GridSearchEvent.QueryChanged(query)) }
    private val onTimeUpOk: () -> Unit = { sink(GridSearchEvent.TimeUpOk) }

    /** One click per title, made once (by id). */
    private val clicks = mutableMapOf<String, () -> Unit>()

    override suspend fun PresenterScope<Internal>.onStart() {
        launch(Work.Session) { clock.session.collect { session -> updateInternal { copy(timeUp = (session as? WatchSession.Ended)?.reason) } } }
    }

    override suspend fun PresenterScope<Internal>.onEvent(event: GridSearchEvent) {
        when (event) {
            GridSearchEvent.TimeUpOk -> internalState.timeUp?.let { reason ->
                clock.end(reason.timeUpEnding())
                navigator.goTo(Accounts)
            }
            is GridSearchEvent.QueryChanged -> {
                updateInternal { copy(query = event.query) }
                val query = event.query.trim()
                if (query.length < MIN_LENGTH) {
                    updateInternal { copy(searching = false, results = null, error = null) }
                    return
                }
                launch(Work.Search) {
                    delay(PAUSE)
                    search(query)
                }
            }
            // In place of this screen (from where it stopped): done or Back, it's the grid.
            is GridSearchEvent.Play -> {
                navigator.back()
                navigator.push(
                    Player(event.item.id, versionId = null, audioId = null, subtitleId = null, startMs = event.item.userData.resumePosition?.inWholeMilliseconds ?: 0),
                )
            }
        }
    }

    /** What matches [query]: shows opened out into their episodes, then only what can play now. */
    private suspend fun PresenterScope<Internal>.search(query: String) = coroutineScope {
        updateInternal { copy(searching = true, error = null) }
        when (val found = library.search(query)) {
            is ApiResult.Error -> updateInternal { copy(searching = false, error = found.type.message) }
            is ApiResult.Content -> {
                val opened = found.value.map { item ->
                    async {
                        when (item.type) {
                            ItemType.SERIES -> library.episodes(item.id).contentOrNull().orEmpty()
                            ItemType.MOVIE, ItemType.EPISODE -> listOf(item)
                            else -> emptyList()
                        }
                    }
                }.awaitAll().flatten()
                val playable = opened.distinctBy { it.id }.filter { item -> item.lengthLeft()?.let(clock::fits) ?: false }.take(MOST)
                updateInternal { copy(searching = false, results = playable) }
            }
        }
    }

    override fun Internal.toUiState() = GridSearchState(
        query = query,
        tiles = results?.map { item -> posterTileOf(item, available = true, onClick = clicks.getOrPut(item.id) { { sink(GridSearchEvent.Play(item)) } }) },
        message = when {
            error != null -> "Couldn't search: $error"
            searching && results == null -> "Looking…"
            results?.isEmpty() == true -> "Nothing called that"
            results == null -> "Type a name: a film, a show, an episode"
            else -> null
        },
        onQueryChange = onQueryChange,
        timeUp = timeUp?.let { reason -> TimeUpNotice(reason.timeUpMessage(), onTimeUpOk) },
    )
}
