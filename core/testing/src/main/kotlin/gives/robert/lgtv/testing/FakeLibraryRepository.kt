package gives.robert.lgtv.testing

import gives.robert.lgtv.data.library.api.ItemChoice
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlaybackReport

/**
 * The one [LibraryRepository] for tests: answers from [library] (set only what a test needs on a
 * [FakeLibraryApi]), with picks in [choices], favourites in [favoriteIds] and reports in [reports].
 */
class FakeLibraryRepository(var library: LibraryApi = FakeLibraryApi()) : LibraryRepository {
    val choices = mutableMapOf<String, ItemChoice>()
    val reports = mutableListOf<PlaybackReport>()
    val favoriteIds = mutableSetOf<String>()

    /** What [rewatched] answers. */
    var rewatchedItems: List<MediaItem> = emptyList()

    /** What [playedThisSignIn] answers. */
    var played: Set<String> = emptySet()
    override val playedThisSignIn: Set<String> get() = played

    override suspend fun fetchHome() = library.fetchHome()
    override suspend fun fetchAll(type: LibraryType) = library.fetchAll(type)
    override suspend fun favorites() = library.favorites()
    override suspend fun randomItems(type: LibraryType, count: Int) = library.randomItems(type, count)
    override suspend fun randomEpisodes(count: Int) = library.randomEpisodes(count)
    override suspend fun search(query: String) = library.search(query)
    override suspend fun details(itemId: String) = library.details(itemId)
    override suspend fun similar(itemId: String, limit: Int) = library.similar(itemId, limit)
    override suspend fun extras(itemId: String) = library.extras(itemId)
    override suspend fun episodes(seriesId: String) = library.episodes(seriesId)
    override suspend fun nextEpisode(episodeId: String) = library.nextEpisode(episodeId)
    override suspend fun previousEpisode(episodeId: String) = library.previousEpisode(episodeId)
    override suspend fun possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?) =
        library.possibleStreams(itemId, versionId, audioId, subtitleId)
    override suspend fun setPlayed(itemId: String, played: Boolean) = library.setPlayed(itemId, played)

    override suspend fun setFavorite(itemId: String, favorite: Boolean): ApiResult<Unit> {
        if (favorite) favoriteIds += itemId else favoriteIds -= itemId
        return library.setFavorite(itemId, favorite)
    }

    override fun reportPlayback(report: PlaybackReport) {
        reports += report
    }

    override suspend fun rewatched(limit: Int): List<MediaItem> = rewatchedItems.take(limit)

    override suspend fun choice(itemId: String): ItemChoice? = choices[itemId]

    override suspend fun saveChoice(itemId: String, choice: ItemChoice) {
        choices[itemId] = choice
    }
}
