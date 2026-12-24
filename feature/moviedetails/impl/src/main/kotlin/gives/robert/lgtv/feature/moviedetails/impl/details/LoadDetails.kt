package gives.robert.lgtv.feature.moviedetails.impl.details

import android.util.Log
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.Picks
import gives.robert.lgtv.data.library.api.picksFor
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.contentOrNull
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.UserData
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope

/** A title's page as loaded. [picks]: what it starts with (the account's last ones, else the server's defaults). */
data class DetailsPage(
    val item: MediaItem,
    val picks: Picks,
    val extras: List<Extra>,
    val similar: List<MediaItem>,
    /** A show's episodes, season by season; empty for a movie. */
    val episodes: List<MediaItem>,
) {
    /** A show's first episode, skipping specials (season 0) when there are others. */
    val firstEpisode: MediaItem? get() = episodes.firstOrNull { episode -> (episode.seasonNumber ?: 1) > 0 } ?: episodes.firstOrNull()
}

/** What changes by watching: the user's state for the title (resume point, watched, favourite), and a show's episodes. */
data class Watching(val userData: UserData, val episodes: List<MediaItem>)

/** Loads a title's page. */
@Inject
class LoadDetails(private val library: LibraryRepository) {

    companion object {
        private const val TAG = "LoadDetails"
    }

    /**
     * The item, its extras and similar titles, all at once (then a show's episodes). Only the
     * item itself is needed: if the others fail, those shelves are just empty.
     */
    suspend operator fun invoke(itemId: String): ApiResult<DetailsPage> = coroutineScope {
        val details = async { library.details(itemId) }
        val extras = async { library.extras(itemId) }
        val similar = async { library.similar(itemId) }
        when (val result = details.await()) {
            is ApiResult.Error -> {
                Log.w(TAG, "details failed: ${result.type}")
                ApiResult.Error(result.type)
            }
            is ApiResult.Content -> {
                val item = result.value
                ApiResult.Content(
                    DetailsPage(
                        item = item,
                        picks = library.choice(item.id).picksFor(item.versions),
                        extras = extras.await().contentOrNull().orEmpty(),
                        similar = similar.await().contentOrNull().orEmpty(),
                        episodes = episodesOf(item),
                    ),
                )
            }
        }
    }

    /** Only what watching changes, again; null if it can't be loaded. */
    suspend fun watching(itemId: String): Watching? {
        val item = library.details(itemId).contentOrNull() ?: return null
        return Watching(item.userData, episodesOf(item))
    }

    /** A show's episodes; none for a movie, or if they can't be loaded. */
    private suspend fun episodesOf(item: MediaItem): List<MediaItem> {
        if (item.type != ItemType.SERIES) return emptyList()
        return when (val result = library.episodes(item.id)) {
            is ApiResult.Content -> result.value
            is ApiResult.Error -> {
                Log.w(TAG, "episodes failed: ${result.type}")
                emptyList()
            }
        }
    }
}
