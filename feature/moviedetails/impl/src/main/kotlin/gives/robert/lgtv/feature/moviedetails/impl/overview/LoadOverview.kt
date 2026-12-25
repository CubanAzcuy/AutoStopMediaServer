package gives.robert.lgtv.feature.moviedetails.impl.overview

import dev.zacsweers.metro.Inject
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.contentOrNull
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem

/** A title, and for a show the episode to watch next (null for a movie or an episode). */
data class OverviewTitle(val item: MediaItem, val nextEpisode: MediaItem?) {
    /** What Play plays. */
    val toPlay: MediaItem get() = nextEpisode ?: item
}

/** Loads a title, and works out which of a show's episodes is next. */
@Inject
class LoadOverview(private val library: LibraryRepository) {

    suspend operator fun invoke(itemId: String): ApiResult<OverviewTitle> = when (val result = library.details(itemId)) {
        is ApiResult.Error -> ApiResult.Error(result.type)
        is ApiResult.Content -> {
            val item = result.value
            ApiResult.Content(OverviewTitle(item, if (item.type == ItemType.SERIES) nextEpisodeOf(item.id) else null))
        }
    }

    /**
     * The one part-way through, else the first not watched after the last one watched, else the
     * first not watched at all, else the first. Specials come last.
     */
    private suspend fun nextEpisodeOf(seriesId: String): MediaItem? {
        val episodes = library.episodes(seriesId).contentOrNull().orEmpty().sortedBy { episode -> if (episode.seasonNumber == 0) 1 else 0 }
        val lastWatched = episodes.indexOfLast { episode -> episode.userData.played && episode.seasonNumber != 0 }
        return episodes.firstOrNull { it.userData.resumePosition != null }
            ?: episodes.drop(lastWatched + 1).firstOrNull { !it.userData.played && it.seasonNumber != 0 }
            ?: episodes.firstOrNull { !it.userData.played }
            ?: episodes.firstOrNull()
    }
}
