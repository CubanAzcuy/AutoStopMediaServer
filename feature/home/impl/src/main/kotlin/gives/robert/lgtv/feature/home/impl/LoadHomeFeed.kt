package gives.robert.lgtv.feature.home.impl

import android.util.Log
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.coroutines.AppDispatchers
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.contentOrNull
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.ShelfKey
import gives.robert.lgtv.sdk.api.library.Shelves
import gives.robert.lgtv.sdk.api.library.shelvesOf
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.isGrid
import gives.robert.lgtv.sdk.session.isSimpleApp
import gives.robert.lgtv.ui.shelf.lengthLeft
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext

/** What Home shows, by look: the usual [Rows], or the grid look's [Grid]. */
sealed interface HomeFeed {
    /** Nothing at all to show. */
    val isEmpty: Boolean

    /** The spotlight's titles and the shelves, in the server's order. */
    data class Rows(val spotlight: List<MediaItem>, val shelves: Shelves) : HomeFeed {
        override val isEmpty: Boolean get() = spotlight.isEmpty() && shelves.values.all { titles -> titles.isEmpty() }
    }

    /** One grid of titles (see [HomeGrid]). */
    data class Grid(val items: List<MediaItem>) : HomeFeed {
        override val isEmpty: Boolean get() = items.isEmpty()
    }
}

/** Loads Home for the signed-in account's look, asking for everything it needs at once. */
@Inject
class LoadHomeFeed(
    private val active: AccountSession,
    private val library: LibraryRepository,
    /** A timed account: the grid only has what fits in the time left. */
    private val clock: WatchClock,
    private val dispatchers: AppDispatchers,
) {

    companion object {
        private const val TAG = "LoadHomeFeed"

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

    /** Home now. [shown]: what's on screen already (the grid keeps what still fits of it). */
    suspend operator fun invoke(shown: HomeFeed?): ApiResult<HomeFeed> = withContext(dispatchers.default) {
        when {
            active.isGrid -> ApiResult.Content(grid((shown as? HomeFeed.Grid)?.items))
            active.isSimpleApp -> simple()
            else -> standard()
        }
    }

    /**
     * The grid look's Home (see [HomeGrid]): its favourites, what it's watched more than once, and
     * random movies and episodes, all already within its age limit and the time left. Shown again:
     * the titles played since, and any that no longer fit, are swapped for new ones; the rest stay.
     */
    private suspend fun grid(shown: List<MediaItem>?): HomeFeed.Grid = coroutineScope {
        val played = library.playedThisSignIn
        val keep = shown.orEmpty().filter { item -> item.id !in played && clock.fitsNow(item) }
        if (shown != null && keep.size == shown.size) return@coroutineScope HomeFeed.Grid(shown)
        val favorites = async { library.favorites().contentOrNull().orEmpty() }
        val rewatched = async { library.rewatched(HomeGrid.SIZE) }
        val randomMovies = async { library.randomItems(LibraryType.MOVIES, GRID_ASK).contentOrNull().orEmpty() }
        val randomEpisodes = async { library.randomEpisodes(GRID_ASK).contentOrNull().orEmpty() }
        HomeFeed.Grid(
            HomeGrid.pick(
                favorites.await(), rewatched.await(), randomMovies.await(), randomEpisodes.await(),
                fits = { item -> clock.fitsNow(item) }, keep = keep, exclude = played,
            ),
        )
    }

    /**
     * A sub account's Home (its library only has titles up to its age): the spotlight is the
     * [KIDS_NEWEST] newest and [KIDS_RANDOM] random titles; then the last thing watched only, up
     * to [KIDS_ROW] random episodes, and up to [KIDS_ROW] random movies. No Latest row.
     */
    private suspend fun simple(): ApiResult<HomeFeed> = coroutineScope {
        val randomMovies = async { library.randomItems(LibraryType.MOVIES, KIDS_ASK).contentOrNull().orEmpty() }
        val randomShows = async { library.randomItems(LibraryType.SHOWS, KIDS_ASK).contentOrNull().orEmpty() }
        val randomEpisodes = async { library.randomEpisodes(KIDS_ASK).contentOrNull().orEmpty() }
        when (val home = library.fetchHome()) {
            is ApiResult.Error -> home
            is ApiResult.Content -> {
                val newest = home.value[ShelfKey.LATEST].orEmpty().take(KIDS_NEWEST)
                val picked = (randomMovies.await() + randomShows.await()).shuffled().filter { item -> newest.none { it.id == item.id } }.take(KIDS_RANDOM)
                val shelves = shelvesOf(
                    ShelfKey.CONTINUE_WATCHING to home.value[ShelfKey.CONTINUE_WATCHING].orEmpty().take(1),
                    ShelfKey.TV to randomEpisodes.await().take(KIDS_ROW),
                    ShelfKey.MOVIES to randomMovies.await().shuffled().take(KIDS_ROW),
                )
                ApiResult.Content(HomeFeed.Rows(newest + picked, shelves))
            }
        }
    }

    /**
     * The home shelves, with the user's favourites and a few random movies for the spotlight, all at
     * once (see [spotlightsOf]). Only the shelves are needed: without the others the spotlight just
     * has fewer cards.
     */
    private suspend fun standard(): ApiResult<HomeFeed> = coroutineScope {
        val favorites = async { library.favorites().contentOrNull().orEmpty() }
        val randomMovies = async { library.randomItems(LibraryType.MOVIES, RANDOM_MOVIES).contentOrNull().orEmpty() }
        when (val home = library.fetchHome()) {
            is ApiResult.Error -> {
                Log.w(TAG, "fetchHome failed: ${home.type}", (home.type as? ApiError.Unknown)?.cause)
                home
            }
            is ApiResult.Content -> ApiResult.Content(HomeFeed.Rows(spotlightsOf(home.value, favorites.await(), randomMovies.await()), home.value))
        }
    }
}

/** What's left of [item] fits in the time left. */
internal fun WatchClock.fitsNow(item: MediaItem): Boolean = item.lengthLeft()?.let(::fits) ?: false
