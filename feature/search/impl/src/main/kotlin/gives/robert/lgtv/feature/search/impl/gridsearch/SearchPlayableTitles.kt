package gives.robert.lgtv.feature.search.impl.gridsearch

import dev.zacsweers.metro.Inject
import gives.robert.lgtv.coroutines.AppDispatchers
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.contentOrNull
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.ui.shelf.lengthLeft
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext

/**
 * What the grid's search finds: movies and episodes as they are, a show as its episodes (so OK
 * always plays), each once, and only what can play now (the age limit and, timed, the time left).
 */
@Inject
class SearchPlayableTitles(
    private val library: LibraryRepository,
    /** A timed account's time: only what fits is found. */
    private val clock: WatchClock,
    private val dispatchers: AppDispatchers,
) {

    companion object {
        /** Most titles found (a long-running show has hundreds of episodes). */
        private const val MOST = 100

        /** Only the first shows found give their episodes (each is a request for all of them). */
        private const val SHOWS_OPENED = 5

        /** Shows whose episodes are asked for at once. */
        private const val EPISODE_LOADS_AT_ONCE = 3
    }

    suspend operator fun invoke(query: String): ApiResult<List<MediaItem>> = withContext(dispatchers.default) {
        when (val found = library.search(query)) {
            is ApiResult.Error -> found
            is ApiResult.Content -> {
                val opened = found.value.filter { item -> item.type == ItemType.SERIES }.take(SHOWS_OPENED).map { show -> show.id }.toSet()
                val loads = Semaphore(EPISODE_LOADS_AT_ONCE)
                ApiResult.Content(
                    found.value.filter { item -> item.type != ItemType.SERIES || item.id in opened }
                        .map { item -> async { playable(item, loads) } }.awaitAll().flatten()
                        .distinctBy { item -> item.id }
                        .filter { item -> item.lengthLeft()?.let(clock::fits) ?: false }
                        .take(MOST),
                )
            }
        }
    }

    /** [item] itself, or a show's episodes (asked for within [loads]). */
    private suspend fun playable(item: MediaItem, loads: Semaphore): List<MediaItem> = when (item.type) {
        ItemType.SERIES -> loads.withPermit { library.episodes(item.id).contentOrNull().orEmpty() }
        ItemType.MOVIE, ItemType.EPISODE -> listOf(item)
        else -> emptyList()
    }
}
