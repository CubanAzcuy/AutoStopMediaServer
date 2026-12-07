package gives.robert.lgtv.feature.home.impl

import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.feature.main.api.timeUpEnding
import gives.robert.lgtv.feature.main.api.timeUpMessage
import gives.robert.lgtv.ui.glass.TimeUpNotice
import gives.robert.lgtv.sdk.session.isSimpleApp
import gives.robert.lgtv.sdk.session.isGrid
import gives.robert.lgtv.feature.search.api.GridSearch
import gives.robert.lgtv.sdk.api.library.shelvesOf
import gives.robert.lgtv.sdk.api.library.ShelfKey
import android.util.Log
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.moviedetails.api.TitleOverview
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.ui.shelf.lengthLeft
import gives.robert.lgtv.ui.shelf.posterTileOf
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.contentOrNull
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.Shelves
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.boardAccent
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.shelf.FactsStyle
import gives.robert.lgtv.ui.shelf.InteractiveMediaItem
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope

// Session-scoped: made from the signed-in user's graph, so it can inject the LibraryRepository.
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(HomePresenter::class)
@Inject
class HomePresenter(
    /** Who's signed in, where. */
    private val active: AccountSession,
    /** The account's library: what it's watched more than once, and what it's played this sign-in (the grid). */
    private val library: LibraryRepository,
    private val phrases: LoadingPhrases,
    /** A timed sub account's time: Home shows what can play now, and ends it when nothing fits. */
    private val clock: WatchClock,
) : StatefulPresenter<SharedEvents, HomeState, HomePresenter.Internal>(Internal()) {

    companion object {
        private const val TAG = "HomePresenter"

        /** Random movies to fall back on for the spotlight (a few, in case some are already in it). */
        private const val RANDOM_MOVIES = 5

        /** An age-limited sub account's Home: the spotlight's newest and random picks, and its rows' size. */
        private const val KIDS_NEWEST = 2
        private const val KIDS_RANDOM = 3
        private const val KIDS_ROW = 12

        /** Asked for, to have [KIDS_ROW] left once the age limit has taken out what's too old. */
        private const val KIDS_ASK = 40

        /** Random movies and episodes asked for, for the grid to pick from. */
        private const val GRID_ASK = 40

    }

    /** Everything the presenter tracks: the home shelves once loaded, or why they couldn't be. */
    data class Internal(
        val opened: Boolean = false,
        val shelves: Shelves = emptyMap(),
        val error: String? = null,
        val spotlights: List<MediaItem> = emptyList(),
        /** The grid look's titles (see [HomeGrid]); null for every other look. */
        val grid: List<MediaItem>? = null,
        /** Why a timed account's time is up; null while it isn't. */
        val timeUp: EndReason? = null,
    )

    /** A card's click, made once (a new lambda per state would make every card look changed). */
    private val onMediaClick: (MediaItem) -> Unit = { sink(SharedEvents.MediaSelected(it)) }

    /** The grid's search: its own screen, listing episodes to play. */
    private val onSearch: () -> Unit = { sink(HomeEvent.SearchClicked) }
    private val onTimeUpOk: () -> Unit = { sink(HomeEvent.TimeUpOk) }

    /** A timed account: Home is worked out again each time it's shown (the time left has changed). */
    private val timed: Boolean get() = clock.session.value != WatchSession.Unlimited

    // ── Start ──────────────────────────────────────────────────────────────────────────────────────

    /** Background work, by key. */
    private enum class Work { Load, Session }

    override suspend fun PresenterScope<Internal>.onStart() {
        launch(Work.Session) { clock.session.collect { session -> updateInternal { copy(timeUp = (session as? WatchSession.Ended)?.reason) } } }
        when {
            // The grid: every time it's shown (after playing, what was watched or no longer fits is swapped).
            active.isGrid -> launch(Work.Load) { loadGrid() }
            // Timed: what fits has changed since last time.
            timed -> launch(Work.Load) { if (active.isSimpleApp) loadSimpleHome() else load() }
            // First time only: coming back to this tab keeps what it loaded.
            else -> launchOnce(Work.Load) { if (active.isSimpleApp) loadSimpleHome() else load() }
        }
    }

    /**
     * The grid look's Home (see [HomeGrid]): its favourites, what it's watched more than once, and
     * random movies and episodes, all already within its age limit and the time left. Shown again:
     * the titles played since, and any that no longer fit, are swapped for new ones; the rest stay.
     * Nothing fits at all (timed): the time's as good as up.
     */
    private suspend fun PresenterScope<Internal>.loadGrid() = coroutineScope {
        val played = library.playedThisSignIn
        val shown = internalState.grid
        val keep = shown.orEmpty().filter { item -> item.id !in played && fitsNow(item) }
        if (shown != null && keep.size == shown.size) return@coroutineScope
        val favorites = async { library.favorites().contentOrNull().orEmpty() }
        val rewatched = async { library.rewatched(HomeGrid.SIZE) }
        val randomMovies = async { library.randomItems(LibraryType.MOVIES, GRID_ASK).contentOrNull().orEmpty() }
        val randomEpisodes = async { library.randomEpisodes(GRID_ASK).contentOrNull().orEmpty() }
        val grid = HomeGrid.pick(
            favorites.await(), rewatched.await(), randomMovies.await(), randomEpisodes.await(),
            fits = { item -> fitsNow(item) }, keep = keep, exclude = played,
        )
        updateInternal { copy(opened = true, grid = grid, error = null) }
        if (grid.isEmpty() && timed) clock.nothingFits()
    }

    /** What's left of [item] fits in the time left. */
    private fun fitsNow(item: MediaItem): Boolean = item.lengthLeft()?.let(clock::fits) ?: false

    /**
     * A sub account's Home (its library only has titles up to its age): the spotlight is the
     * [KIDS_NEWEST] newest and [KIDS_RANDOM] random titles; then the last thing watched only, up
     * to [KIDS_ROW] random episodes, and up to [KIDS_ROW] random movies. No Latest row.
     */
    private suspend fun PresenterScope<Internal>.loadSimpleHome() = coroutineScope {
        val randomMovies = async { library.randomItems(LibraryType.MOVIES, KIDS_ASK).contentOrNull().orEmpty() }
        val randomShows = async { library.randomItems(LibraryType.SHOWS, KIDS_ASK).contentOrNull().orEmpty() }
        val randomEpisodes = async { library.randomEpisodes(KIDS_ASK).contentOrNull().orEmpty() }
        val result = library.fetchHome()
        if (result is ApiResult.Error) {
            updateInternal { copy(opened = true, error = result.type.message) }
            return@coroutineScope
        }
        val home = (result as ApiResult.Content).value
        val newest = home[ShelfKey.LATEST].orEmpty().take(KIDS_NEWEST)
        val picked = (randomMovies.await() + randomShows.await()).shuffled().filter { item -> newest.none { it.id == item.id } }.take(KIDS_RANDOM)
        val shelves = shelvesOf(
            ShelfKey.CONTINUE_WATCHING to home[ShelfKey.CONTINUE_WATCHING].orEmpty().take(1),
            ShelfKey.TV to randomEpisodes.await().take(KIDS_ROW),
            ShelfKey.MOVIES to randomMovies.await().shuffled().take(KIDS_ROW),
        )
        updateInternal { copy(opened = true, spotlights = newest + picked, shelves = shelves, error = null) }
        if (timed && shelves.values.all { it.isEmpty() } && picked.isEmpty() && newest.isEmpty()) clock.nothingFits()
    }

    // ── Self mutations ─────────────────────────────────────────────────────────────────────────────

    /**
     * Loads the home shelves, with the user's favourites and a few random movies for the
     * spotlight, all at once (see [spotlightsOf]). Only the shelves are needed: without the others
     * the spotlight just has fewer cards. A 401 has already ended the session by the time this
     * sees the error, so only other errors are shown.
     */
    private suspend fun PresenterScope<Internal>.load() = coroutineScope {
        val favorites = async { library.favorites().contentOrNull().orEmpty() }
        val randomMovies = async { library.randomItems(LibraryType.MOVIES, RANDOM_MOVIES).contentOrNull().orEmpty() }
        val result = library.fetchHome()
        if (result is ApiResult.Error) Log.w(TAG, "fetchHome failed: ${result.type}", (result.type as? ApiError.Unknown)?.cause)
        val spotlights = (result as? ApiResult.Content)?.let { home -> spotlightsOf(home.value, favorites.await(), randomMovies.await()) }
        updateInternal {
            when (result) {
                is ApiResult.Content -> copy(opened = true, spotlights = spotlights.orEmpty(), shelves = result.value, error = null)
                is ApiResult.Error -> copy(opened = true, error = result.type.message)
            }
        }
    }

    // ── Events in ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: SharedEvents) {
        when (event) {
            // Shared: a movie or show opens its details page (inside Main); an episode (or another
            // video) plays from where it stopped, with the account's picks, as in Search.
            is SharedEvents.MediaSelected -> when {
                // The grid: OK plays it (from where it stopped).
                active.isGrid -> navigator.push(playerFor(event.media))
                // The simple look: everything opens its overview (episodes too).
                active.isSimpleApp -> navigator.push(TitleOverview(event.media.id))
                event.media.type == ItemType.MOVIE || event.media.type == ItemType.SERIES -> navigator.push(MovieDetails(event.media.id))
                else -> navigator.push(playerFor(event.media))
            }
            HomeEvent.SearchClicked -> navigator.push(GridSearch)
            HomeEvent.TimeUpOk -> internalState.timeUp?.let { reason ->
                clock.end(reason.timeUpEnding())
                navigator.goTo(Accounts)
            }
        }
    }

    /** [item] in the player, from where it stopped, with the account's picks. */
    private fun playerFor(item: MediaItem) =
        Player(item.id, versionId = null, audioId = null, subtitleId = null, startMs = item.userData.resumePosition?.inWholeMilliseconds ?: 0)

    // ── Internal state out ─────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState() = HomeState(
        opened = opened,
        loadingMessage = phrases.message(Destination.Home, active.kind.boardAccent()).takeIf { !opened },
        spotlight = spotlights.map { it.interactive() },
        grid = grid?.map { item -> posterTileOf(item, available = fitsNow(item)) { onMediaClick(item) } },
        onSearch = onSearch.takeIf { grid != null },
        // mapValues keeps the keys and their order.
        shelves = shelves.mapValues { (_, items) -> items.map { it.interactive() } },
        error = error,
        timeUp = timeUp?.let { reason -> TimeUpNotice(reason.timeUpMessage(), onTimeUpOk) },
    )

    /** This item with its click: sends [SharedEvents.MediaSelected] for it. */
    private fun MediaItem.interactive() = InteractiveMediaItem.of(this, FactsStyle.Badges) { onMediaClick(this) }
}
