package gives.robert.lgtv.sdk.plex

import android.util.Log
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiException
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.Library
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlayMethod
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.RatingCeiling
import gives.robert.lgtv.sdk.api.library.ShelfKey
import gives.robert.lgtv.sdk.api.library.Shelves
import gives.robert.lgtv.sdk.api.library.StreamFormat
import gives.robert.lgtv.sdk.api.library.shelvesOf
import gives.robert.lgtv.sdk.api.onUnauthorized
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.server.SessionProvider
import gives.robert.lgtv.sdk.plex.http.PlexApiClient
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import java.util.UUID

/** Browsing a Plex server, as [sessionProvider]'s user. */
class PlexLibraryApi(
    private val client: PlexClient,
    private val sessionProvider: SessionProvider,
    /** Called when the server rejects this session's token (401): the session graph ends it. */
    private val onUnauthorized: suspend () -> Unit,
    /** Lists only titles rated up to it (Plex leaves out the ratings above; unrated ones stay); null: all. */
    private val ceiling: RatingCeiling? = null,
) : LibraryApi {

    /** The ratings Plex is asked to leave out (none without a ceiling). */
    private val excluded = ceiling?.excluded.orEmpty()

    companion object {
        /** Items per Home row: more than a row loops from (MediaRowDefaults.LoopFrom), so none repeat on screen. */
        private const val HOME_ROW_SIZE = 20

        /** Plex's type number for episodes (in a show section's /all). */
        private const val PLEX_EPISODE_TYPE = 4

        /** What Recently Added asks for: it lists new episodes as their season, which the app skips. */
        private const val RECENT_REQUEST_SIZE = 60
    }

    /** [block] as the signed-in session, failures as errors (see PlexClient.run); a 401 calls [onUnauthorized]. */
    private suspend inline fun <T> run(
        address: String? = null,
        crossinline block: suspend PlexClient.(Session) -> T,
    ): ApiResult<T> = client.run(sessionProvider, address, block).onUnauthorized(onUnauthorized)

    override suspend fun libraries(): ApiResult<List<Library>> = run { session ->
        // Movie and show libraries only: music, photos… are left out.
        server(session).libraryApi.getSections().content.mapNotNull { section ->
            if (section.key.isBlank()) return@mapNotNull null
            section.type.toLibraryType()?.let { Library(id = section.key, name = section.title, type = it) }
        }
    }

    override suspend fun items(library: Library, startIndex: Int, limit: Int): ApiResult<List<MediaItem>> = run { session ->
        server(session).libraryApi.getSectionItems(library.id, startIndex, limit, excluded).content.mapNotNull { it.toMediaItem(session, library.id) }
    }

    /** Movies, shows and episodes only: Plex's search also finds clips (extras), which have no page. */
    override suspend fun search(query: String): ApiResult<List<MediaItem>> = run { session ->
        server(session).searchApi.search(query, limit = 50).content
            .mapNotNull { metadata -> metadata.toMediaItem(session, libraryId = null) }
            .filter { item -> item.type != ItemType.VIDEO }
    }

    override suspend fun details(itemId: String): ApiResult<MediaItem> = run { session ->
        // The single-item call has every field, its Media (versions) with their streams included.
        val item = server(session).libraryApi.getMetadata(itemId).content ?: throw ApiException(ApiError.NotFound("Item $itemId"))
        item.toMediaItem(session, libraryId = null) ?: throw ApiException(ApiError.NotFound("Item $itemId"))
    }

    /**
     * Direct play (the version's file as it is), then Plex's HLS stream (copying what this device
     * plays, re-encoding the rest). Plex doesn't take a device profile here, so direct play is
     * always offered first; if this box can't play it, the player falls back to the next. Headers:
     * the same as our API calls (client identifier, product, device…, token).
     */
    override suspend fun possibleStreams(
        itemId: String,
        versionId: String?,
        audioId: String?,
        subtitleId: String?,
    ): ApiResult<List<PlaybackStream>> = run { session ->
        val server = server(session)
        val item = server.libraryApi.getMetadata(itemId).content ?: throw ApiException(ApiError.NotFound("Item $itemId"))
        val index = item.media.indexOfFirst { it.id.toString() == versionId }.coerceAtLeast(0)
        val media = item.media.getOrNull(index) ?: throw ApiException(ApiError.NotFound("A version of $itemId"))
        val headers = server.requestHeaders()
        val playSessionId = UUID.randomUUID().toString()
        // Both, always, so either can be picked: the file as it is, then Plex's HLS stream.
        listOfNotNull(
            media.part.firstOrNull()?.key?.let { key ->
                PlaybackStream(PlayMethod.DIRECT_PLAY, StreamFormat.FILE, server.partUrl(key), headers, container = media.container)
            },
            PlaybackStream(
                method = PlayMethod.TRANSCODE,
                format = StreamFormat.HLS,
                url = server.transcodeUrl(itemId, index, audioId, subtitleId, playSessionId),
                headers = headers + ("X-Plex-Session-Identifier" to playSessionId),
                playSessionId = playSessionId,
            ),
        )
    }

    override suspend fun similar(itemId: String, limit: Int): ApiResult<List<MediaItem>> = run { session -> server(session).libraryApi.getSimilar(itemId, limit).content.mapNotNull { it.toMediaItem(session, libraryId = null) } }

    override suspend fun episodes(seriesId: String): ApiResult<List<MediaItem>> = run { session ->
        server(session).libraryApi.getAllEpisodes(seriesId).content.mapNotNull { episode -> episode.toMediaItem(session, libraryId = null) }
    }

    override suspend fun nextEpisode(episodeId: String): ApiResult<MediaItem?> = neighbour(episodeId, offset = 1)

    override suspend fun previousEpisode(episodeId: String): ApiResult<MediaItem?> = neighbour(episodeId, offset = -1)

    /** Its show's episodes in order, and the one [offset] places from it. */
    private suspend fun neighbour(episodeId: String, offset: Int): ApiResult<MediaItem?> = run { session ->
        val library = server(session).libraryApi
        val showKey = library.getMetadata(episodeId).content?.grandparentRatingKey ?: return@run null
        val episodes = library.getAllEpisodes(showKey).content
        val index = episodes.indexOfFirst { episode -> episode.ratingKey == episodeId }
        episodes.getOrNull(index + offset)?.takeIf { index >= 0 }?.toMediaItem(session, libraryId = null)
    }

    override suspend fun extras(itemId: String): ApiResult<List<Extra>> = run { session -> server(session).libraryApi.getExtras(itemId).content.mapNotNull { it.toExtra(session) } }

    override suspend fun setPlayed(itemId: String, played: Boolean): ApiResult<Unit> = run { session ->
        server(session).libraryApi.setWatched(itemId, played)
        Unit
    }

    /** Plex has no favourites on the server (its Watchlist is a plex.tv account feature). */
    override suspend fun setFavorite(itemId: String, favorite: Boolean): ApiResult<Unit> =
        ApiResult.Error(ApiError.NotSupported("keep favourites"))

    override suspend fun favorites(): ApiResult<List<MediaItem>> =
        ApiResult.Error(ApiError.NotSupported("keep favourites"))

    /** [count] at random from each section of the kind, then [count] of those at random. */
    override suspend fun randomItems(type: LibraryType, count: Int): ApiResult<List<MediaItem>> = run { session ->
        val library = server(session).libraryApi
        val sections = library.getSections().content.filter { section -> section.key.isNotBlank() && section.type.toLibraryType() == type }
        coroutineScope {
            sections.map { section ->
                async {
                    library.getRandomSectionItems(section.key, count, excludedRatings = excluded).content.mapNotNull { metadata ->
                        metadata.toMediaItem(session, section.key)
                    }
                }
            }.awaitAll().flatten().shuffled().take(count)
        }
    }

    override suspend fun randomEpisodes(count: Int): ApiResult<List<MediaItem>> = run { session ->
        val library = server(session).libraryApi
        val shows = library.getSections().content.filter { section -> section.key.isNotBlank() && section.type.toLibraryType() == LibraryType.SHOWS }
        coroutineScope {
            shows.map { section ->
                async {
                    library.getRandomSectionItems(section.key, count, type = PLEX_EPISODE_TYPE, excludedRatings = excluded).content.mapNotNull { metadata ->
                        metadata.toMediaItem(session, section.key)
                    }
                }
            }.awaitAll().flatten().shuffled().take(count)
        }
    }

    /** Each section of the kind, all at once, then merged A–Z by Plex's sort titles. */
    override suspend fun fetchAll(type: LibraryType): ApiResult<List<MediaItem>> = run { session ->
        val library = server(session).libraryApi
        val sections = library.getSections().content.filter { section -> section.key.isNotBlank() && section.type.toLibraryType() == type }
        coroutineScope {
            sections.map { section ->
                async {
                    library.getAllSectionItems(section.key, excluded).mapNotNull { metadata ->
                        metadata.toMediaItem(session, section.key)
                    }
                }
            }.awaitAll().flatten().sortedByTitle()
        }
    }

    /**
     * Plex's timeline: playing / paused while it runs, stopped at the end. A stopped server stream
     * (its [PlaybackStream.playSessionId] is the `session` its URL was made with) has its transcode
     * stopped too: Plex would keep it running.
     */
    override suspend fun reportPlayback(report: PlaybackReport): ApiResult<Unit> = run { session ->
        val state = when {
            report.event == PlaybackEvent.STOPPED -> "stopped"
            report.paused -> "paused"
            else -> "playing"
        }
        val transcode = report.stream.playSessionId?.takeIf { report.event == PlaybackEvent.STOPPED && report.stream.method != PlayMethod.DIRECT_PLAY }
        if (transcode != null) stopQuietly(server(session), transcode)
        server(session).libraryApi.reportTimeline(report.itemId, state, report.position.inWholeMilliseconds, report.duration?.inWholeMilliseconds)
        Unit
    }

    /** Stops the transcode [transcodeSession], as well as it can: the report goes either way. */
    private suspend fun stopQuietly(server: PlexApiClient, transcodeSession: String) {
        try {
            server.libraryApi.stopTranscode(transcodeSession)
        } catch (exception: CancellationException) {
            throw exception
        } catch (exception: Exception) {
            // The kind only: its message can name the server.
            Log.w(PlexClient.TAG, "stopping the transcode failed: ${exception::class.simpleName}")
        }
    }

    override suspend fun fetchHome(): ApiResult<Shelves> = run { session ->
        // Both at once, in their own scope (see JellyfinLibraryApi.fetchHome).
        coroutineScope {
            val library = server(session).libraryApi
            val onDeck = async { library.getOnDeck(HOME_ROW_SIZE).content.mapNotNull { it.toMediaItem(session, libraryId = null) } }
            val recent = async {
                library.getRecentlyAdded(RECENT_REQUEST_SIZE).content.mapNotNull { it.toMediaItem(session, libraryId = null) }.take(HOME_ROW_SIZE)
            }
            shelvesOf(ShelfKey.CONTINUE_WATCHING to onDeck.await(), ShelfKey.LATEST to recent.await())
        }
    }
}
