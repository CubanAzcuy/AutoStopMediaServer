package gives.robert.lgtv.testing

import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.Library
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.Shelves

/**
 * The one [LibraryApi] for tests. Set the answers a test needs; any call left unset fails the
 * test, so a presenter calling something unexpected shows up.
 *
 * ```
 * val library = FakeLibraryApi(details = ApiResult.Content(movie), similar = ApiResult.Content(emptyList()))
 * ```
 * [fetchedAll] records which types fetchAll was asked for; [searches] the search words;
 * [detailsAsked] the ids details was asked for; [reports] the playback reports sent.
 */
class FakeLibraryApi(
    private val libraries: ApiResult<List<Library>>? = null,
    private val items: ApiResult<List<MediaItem>>? = null,
    private val search: ApiResult<List<MediaItem>>? = null,
    private val details: ApiResult<MediaItem>? = null,
    private val similar: ApiResult<List<MediaItem>>? = null,
    private val extras: ApiResult<List<Extra>>? = null,
    private val episodes: ApiResult<List<MediaItem>>? = null,
    private val nextEpisode: ApiResult<MediaItem?>? = null,
    private val previousEpisode: ApiResult<MediaItem?>? = null,
    private val setPlayed: ApiResult<Unit>? = null,
    private val setFavorite: ApiResult<Unit>? = null,
    private val possibleStreams: ApiResult<List<PlaybackStream>>? = null,
    private val home: ApiResult<Shelves>? = null,
    private val all: ApiResult<List<MediaItem>>? = null,
    private val favorites: ApiResult<List<MediaItem>>? = null,
    private val randomItems: ApiResult<List<MediaItem>>? = null,
    private val randomEpisodes: ApiResult<List<MediaItem>>? = null,
    private val reportPlayback: ApiResult<Unit>? = null,
) : LibraryApi {
    val fetchedAll = mutableListOf<LibraryType>()
    val searches = mutableListOf<String>()
    val detailsAsked = mutableListOf<String>()
    val reports = mutableListOf<PlaybackReport>()

    override suspend fun libraries() = libraries.orFail("libraries")

    override suspend fun items(library: Library, startIndex: Int, limit: Int) = items.orFail("items")

    override suspend fun search(query: String): ApiResult<List<MediaItem>> {
        searches += query
        return search.orFail("search")
    }

    override suspend fun details(itemId: String): ApiResult<MediaItem> {
        detailsAsked += itemId
        return details.orFail("details")
    }

    override suspend fun similar(itemId: String, limit: Int) = similar.orFail("similar")

    override suspend fun extras(itemId: String) = extras.orFail("extras")

    override suspend fun episodes(seriesId: String) = episodes.orFail("episodes")

    override suspend fun nextEpisode(episodeId: String) = nextEpisode.orFail("nextEpisode")

    override suspend fun previousEpisode(episodeId: String) = previousEpisode.orFail("previousEpisode")

    override suspend fun setPlayed(itemId: String, played: Boolean) = setPlayed.orFail("setPlayed")

    override suspend fun setFavorite(itemId: String, favorite: Boolean) = setFavorite.orFail("setFavorite")

    override suspend fun possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?) =
        possibleStreams.orFail("possibleStreams")

    override suspend fun fetchHome() = home.orFail("fetchHome")

    override suspend fun fetchAll(type: LibraryType): ApiResult<List<MediaItem>> {
        fetchedAll += type
        return all.orFail("fetchAll")
    }

    override suspend fun favorites() = favorites.orFail("favorites")

    override suspend fun randomItems(type: LibraryType, count: Int) = randomItems.orFail("randomItems")
    override suspend fun randomEpisodes(count: Int) = randomEpisodes.orFail("randomEpisodes")

    override suspend fun reportPlayback(report: PlaybackReport): ApiResult<Unit> {
        reports += report
        return reportPlayback.orFail("reportPlayback")
    }
}

/** The answer the test set, or a failure naming the call it didn't expect. */
internal fun <T> ApiResult<T>?.orFail(call: String): ApiResult<T> =
    this ?: throw AssertionError("$call wasn't expected in this test (no answer set)")
