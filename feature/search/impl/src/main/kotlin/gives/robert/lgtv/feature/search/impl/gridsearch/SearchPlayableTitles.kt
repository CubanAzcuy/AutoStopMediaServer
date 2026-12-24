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
    }

    suspend operator fun invoke(query: String): ApiResult<List<MediaItem>> = withContext(dispatchers.default) {
        when (val found = library.search(query)) {
            is ApiResult.Error -> found
            is ApiResult.Content -> ApiResult.Content(
                found.value.map { item -> async { playable(item) } }.awaitAll().flatten()
                    .distinctBy { item -> item.id }
                    .filter { item -> item.lengthLeft()?.let(clock::fits) ?: false }
                    .take(MOST),
            )
        }
    }

    /** [item] itself, or a show's episodes. */
    private suspend fun playable(item: MediaItem): List<MediaItem> = when (item.type) {
        ItemType.SERIES -> library.episodes(item.id).contentOrNull().orEmpty()
        ItemType.MOVIE, ItemType.EPISODE -> listOf(item)
        else -> emptyList()
    }
}
