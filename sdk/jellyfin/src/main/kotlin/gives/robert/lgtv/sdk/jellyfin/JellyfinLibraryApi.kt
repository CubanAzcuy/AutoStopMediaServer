package gives.robert.lgtv.sdk.jellyfin

import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiException
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.ExtraKind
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
import gives.robert.lgtv.sdk.api.toUUID
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import org.jellyfin.sdk.api.client.ApiClient
import org.jellyfin.sdk.api.client.extensions.libraryApi
import org.jellyfin.sdk.api.client.extensions.mediaInfoApi
import org.jellyfin.sdk.api.client.extensions.sessionApi
import org.jellyfin.sdk.api.client.extensions.showApi
import org.jellyfin.sdk.api.client.extensions.userDataApi
import org.jellyfin.sdk.api.client.extensions.userViewApi
import org.jellyfin.sdk.api.client.util.AuthorizationHeaderBuilder
import org.jellyfin.sdk.model.api.BaseItemKind
import org.jellyfin.sdk.model.api.CollectionType
import org.jellyfin.sdk.model.api.ImageType
import org.jellyfin.sdk.model.api.ItemSortBy
import org.jellyfin.sdk.model.api.MediaSourceInfo
import org.jellyfin.sdk.model.api.MediaStreamProtocol
import org.jellyfin.sdk.model.api.PlaybackInfoDto
import org.jellyfin.sdk.model.api.PlaybackOrder
import org.jellyfin.sdk.model.api.PlaybackProgressInfo
import org.jellyfin.sdk.model.api.PlaybackStartInfo
import org.jellyfin.sdk.model.api.PlaybackStopInfo
import org.jellyfin.sdk.model.api.RepeatMode
import org.jellyfin.sdk.model.api.SortOrder
import java.net.URI

/** Browsing a Jellyfin server, as [sessionProvider]'s user. Movies, shows and episodes only. */
class JellyfinLibraryApi(
    private val client: JellyfinClient,
    private val sessionProvider: SessionProvider,
    /** Called when the server rejects this session's token (401): the session graph ends it. */
    private val onUnauthorized: suspend () -> Unit,
    /** Lists only titles rated up to it (Jellyfin's maxOfficialRating; unrated ones stay); null: all. */
    private val ceiling: RatingCeiling? = null,
) : LibraryApi {

    companion object {
        /** Jellyfin positions are in ticks: 10,000 to a millisecond. */
        private const val TICKS_PER_MS = 10_000L

        /** Items per Home row: more than a row loops from (MediaRowDefaults.LoopFrom), so none repeat on screen. */
        private const val HOME_ROW_SIZE = 20

        /**
         * What Latest asks for: Jellyfin limits before it groups episodes into their show, so 12
         * new episodes of one show come back as 1 item. Ask for plenty, keep [HOME_ROW_SIZE].
         */
        private const val LATEST_REQUEST_SIZE = 100

        /** Titles asked for at a time by [fetchAll]. */
        private const val PAGE_SIZE = 200

        /** The kinds we show (see ItemType). */
        private val SHOWN_KINDS = listOf(BaseItemKind.MOVIE, BaseItemKind.SERIES, BaseItemKind.EPISODE)

        /** The picture kinds [gives.robert.lgtv.sdk.api.library.Artwork] uses: ask for their tags. */
        private val IMAGE_TYPES = listOf(ImageType.PRIMARY, ImageType.BACKDROP, ImageType.THUMB, ImageType.LOGO, ImageType.BANNER)
    }

    /** Built per request: where the sound goes (HDMI or Bluetooth) changes what can pass through. */
    private val deviceProfile get() = deviceProfile(client.appContext)

    override suspend fun libraries(): ApiResult<List<Library>> = run { session ->
        apiForSession(session).userViewApi.getUserViews(userId = session.userUuid()).content.items.mapNotNull {
            // Movie and show libraries only: music, books, mixed folders… are left out.
            val type = when (it.collectionType) {
                CollectionType.MOVIES -> LibraryType.MOVIES
                CollectionType.TVSHOWS -> LibraryType.SHOWS
                else -> return@mapNotNull null
            }
            Library(id = it.id.toString(), name = it.name.orEmpty(), type = type)
        }
    }

    override suspend fun items(
        library: Library,
        startIndex: Int,
        limit: Int
    ): ApiResult<List<MediaItem>> = run { session ->
        val kinds = when (library.type) {
            LibraryType.MOVIES -> listOf(BaseItemKind.MOVIE)
            LibraryType.SHOWS -> listOf(BaseItemKind.SERIES)
        }
        apiForSession(session).libraryApi.getItems(
            userId = session.userUuid(),
            maxOfficialRating = ceiling?.highest,
            parentId = library.id.toUUID(),
            startIndex = startIndex,
            limit = limit,
            recursive = true,
            includeItemTypes = kinds,
            fields = LIST_FIELDS,
            enableImageTypes = IMAGE_TYPES,
        ).content.items.mapNotNull { it.toMediaItem(session, libraryId = library.id) }
    }

    override suspend fun search(query: String): ApiResult<List<MediaItem>> = run { session ->
        apiForSession(session).libraryApi.getItems(
            userId = session.userUuid(),
            maxOfficialRating = ceiling?.highest,
            searchTerm = query,
            recursive = true,
            limit = 50,
            includeItemTypes = SHOWN_KINDS,
            fields = LIST_FIELDS,
            enableImageTypes = IMAGE_TYPES,
        ).content.items.mapNotNull { it.toMediaItem(session, libraryId = null) }
    }

    override suspend fun details(itemId: String): ApiResult<MediaItem> = run { session ->
        // The single-item call returns every field, media sources and their streams included.
        val item = apiForSession(session).libraryApi.getItem(
            itemId = itemId.toUUID(),
            userId = session.userUuid()
        ).content
        item.toMediaItem(session, libraryId = null)
            ?: throw ApiException(ApiError.NotFound("Item $itemId"))
    }

    override suspend fun similar(itemId: String, limit: Int): ApiResult<List<MediaItem>> = run { session ->
            apiForSession(session).libraryApi.getSimilarItems(
                itemId = itemId.toUUID(),
                userId = session.userUuid(),
                limit = limit,
                fields = LIST_FIELDS,
            ).content.items.mapNotNull { it.toMediaItem(session, libraryId = null) }
    }

    override suspend fun episodes(seriesId: String): ApiResult<List<MediaItem>> = run { session ->
        apiForSession(session).showApi.getEpisodes(
            seriesId = seriesId.toUUID(),
            userId = session.userUuid(),
            fields = LIST_FIELDS,
            enableImageTypes = IMAGE_TYPES,
            enableUserData = true,
        ).content.items.mapNotNull { episode -> episode.toMediaItem(session, libraryId = null) }
    }

    override suspend fun nextEpisode(episodeId: String): ApiResult<MediaItem?> = neighbour(episodeId, offset = 1)

    override suspend fun previousEpisode(episodeId: String): ApiResult<MediaItem?> = neighbour(episodeId, offset = -1)

    /** The episode [offset] places from [episodeId] (Jellyfin's adjacentTo: the one before, it, the one after). */
    private suspend fun neighbour(episodeId: String, offset: Int): ApiResult<MediaItem?> = run { session ->
        val api = apiForSession(session)
        val episode = api.libraryApi.getItem(itemId = episodeId.toUUID(), userId = session.userUuid()).content
        val seriesId = episode.seriesId ?: return@run null
        val around = api.showApi.getEpisodes(
            seriesId = seriesId,
            userId = session.userUuid(),
            adjacentTo = episode.id,
            fields = LIST_FIELDS,
            enableImageTypes = IMAGE_TYPES,
        ).content.items
        val index = around.indexOfFirst { item -> item.id == episode.id }
        around.getOrNull(index + offset)?.takeIf { index >= 0 }?.toMediaItem(session, libraryId = null)
    }

    override suspend fun extras(itemId: String): ApiResult<List<Extra>> = run { session ->
        // Trailers that are files on the server, then the rest (featurettes, deleted scenes…).
        coroutineScope {
            val api = apiForSession(session)
            val uuid = itemId.toUUID()
            val trailers = async {
                api.libraryApi.getLocalTrailers(
                    itemId = uuid,
                    userId = session.userUuid()
                ).content
            }
            val features = async {
                api.libraryApi.getSpecialFeatures(
                    itemId = uuid,
                    userId = session.userUuid()
                ).content
            }
            trailers.await().map { it.toExtra(session.baseUrl, fallback = ExtraKind.TRAILER) } +
                    features.await().map { it.toExtra(session.baseUrl) }
        }
    }

    override suspend fun setPlayed(itemId: String, played: Boolean): ApiResult<Unit> = run { session ->
            val api = apiForSession(session).userDataApi
            val uuid = itemId.toUUID()
            if (played) api.markPlayedItem(
                itemId = uuid,
                userId = session.userUuid()
            ) else api.markUnplayedItem(itemId = uuid, userId = session.userUuid())
            Unit
    }

    override suspend fun setFavorite(itemId: String, favorite: Boolean): ApiResult<Unit> = run { session ->
            val api = apiForSession(session).userDataApi
            val uuid = itemId.toUUID()
            if (favorite) api.markFavoriteItem(
                itemId = uuid,
                userId = session.userUuid()
            ) else api.unmarkFavoriteItem(itemId = uuid, userId = session.userUuid())
            Unit
    }

    /**
     * Every item of the kind, recursively from the user's root, sorted by the server. [PAGE_SIZE] at
     * a time: one reply with everything (each file's tracks included) can be more than the app's
     * memory. Of the tracks only the video is kept, for the badges; `details` has them all.
     */
    override suspend fun fetchAll(type: LibraryType): ApiResult<List<MediaItem>> = run { session ->
        val titles = mutableListOf<MediaItem>()
        var startIndex = 0
        do {
            val page = apiForSession(session).libraryApi.getItems(
                userId = session.userUuid(),
                maxOfficialRating = ceiling?.highest,
                startIndex = startIndex,
                limit = PAGE_SIZE,
                recursive = true,
                includeItemTypes = listOf(type.itemKind()),
                sortBy = listOf(ItemSortBy.SORT_NAME),
                sortOrder = listOf(SortOrder.ASCENDING),
                fields = LIST_FIELDS,
                enableImageTypes = IMAGE_TYPES,
            ).content.items
            page.mapNotNullTo(titles) { item -> item.toMediaItem(session, libraryId = null)?.withVideoOnly() }
            startIndex += page.size
        } while (page.size == PAGE_SIZE)
        // Titles added while it was reading can move one onto the next page as well.
        titles.distinctBy { title -> title.id }
    }

    private fun MediaItem.withVideoOnly() = copy(versions = versions.map { version -> version.copy(audio = emptyList(), subtitles = emptyList()) })

    override suspend fun favorites(): ApiResult<List<MediaItem>> = run { session ->
        apiForSession(session).libraryApi.getItems(
            userId = session.userUuid(),
            maxOfficialRating = ceiling?.highest,
            recursive = true,
            isFavorite = true,
            includeItemTypes = listOf(BaseItemKind.MOVIE, BaseItemKind.SERIES),
            fields = LIST_FIELDS,
            enableImageTypes = IMAGE_TYPES,
        ).content.items.mapNotNull { item -> item.toMediaItem(session, libraryId = null) }
    }

    override suspend fun randomItems(type: LibraryType, count: Int): ApiResult<List<MediaItem>> = run { session ->
        apiForSession(session).libraryApi.getItems(
            userId = session.userUuid(),
            maxOfficialRating = ceiling?.highest,
            recursive = true,
            includeItemTypes = listOf(type.itemKind()),
            sortBy = listOf(ItemSortBy.RANDOM),
            limit = count,
            fields = LIST_FIELDS,
            enableImageTypes = IMAGE_TYPES,
        ).content.items.mapNotNull { item -> item.toMediaItem(session, libraryId = null) }
    }

    override suspend fun randomEpisodes(count: Int): ApiResult<List<MediaItem>> = run { session ->
        apiForSession(session).libraryApi.getItems(
            userId = session.userUuid(),
            maxOfficialRating = ceiling?.highest,
            recursive = true,
            includeItemTypes = listOf(BaseItemKind.EPISODE),
            sortBy = listOf(ItemSortBy.RANDOM),
            limit = count,
            fields = LIST_FIELDS,
            enableImageTypes = IMAGE_TYPES,
        ).content.items.mapNotNull { item -> item.toMediaItem(session, libraryId = null) }
    }

    /** Jellyfin's playback reports: start, progress (also pause / play), stopped. Positions in ticks. */
    override suspend fun reportPlayback(report: PlaybackReport): ApiResult<Unit> = run { session ->
        val api = apiForSession(session).sessionApi
        val itemId = report.itemId.toUUID()
        val ticks = report.position.inWholeMilliseconds * TICKS_PER_MS
        val method = report.stream.method.toJellyfin()
        val audio = report.audioId?.toIntOrNull()
        val subtitle = report.subtitleId?.toIntOrNull() ?: -1
        when (report.event) {
            PlaybackEvent.STARTED -> api.reportPlaybackStart(
                PlaybackStartInfo(
                    canSeek = true, itemId = itemId, mediaSourceId = report.versionId,
                    audioStreamIndex = audio, subtitleStreamIndex = subtitle,
                    isPaused = report.paused, isMuted = false, positionTicks = ticks,
                    playMethod = method, playSessionId = report.stream.playSessionId,
                    repeatMode = RepeatMode.REPEAT_NONE, playbackOrder = PlaybackOrder.DEFAULT,
                ),
            )
            PlaybackEvent.PROGRESS -> api.reportPlaybackProgress(
                PlaybackProgressInfo(
                    canSeek = true, itemId = itemId, mediaSourceId = report.versionId,
                    audioStreamIndex = audio, subtitleStreamIndex = subtitle,
                    isPaused = report.paused, isMuted = false, positionTicks = ticks,
                    playMethod = method, playSessionId = report.stream.playSessionId,
                    repeatMode = RepeatMode.REPEAT_NONE, playbackOrder = PlaybackOrder.DEFAULT,
                ),
            )
            PlaybackEvent.STOPPED -> api.reportPlaybackStopped(
                PlaybackStopInfo(
                    itemId = itemId, mediaSourceId = report.versionId, positionTicks = ticks,
                    playSessionId = report.stream.playSessionId, failed = false,
                ),
            )
        }
        Unit
    }

    override suspend fun fetchHome(): ApiResult<Shelves> = run { session ->
        // Its own scope: both requests run at once, it waits for both, and a failure cancels
        // the other and comes back as an error (via call), never touching the caller's scope.
        coroutineScope {
            val api = apiForSession(session)
            val resume = async {
                api.libraryApi.getResumeItems(
                    userId = session.userUuid(),
                    includeItemTypes = listOf(BaseItemKind.MOVIE, BaseItemKind.EPISODE),
                    limit = HOME_ROW_SIZE,
                    fields = LIST_FIELDS,
                    enableImageTypes = IMAGE_TYPES,
                ).content.items.mapNotNull { it.toMediaItem(session, libraryId = null) }
            }
            val latest = async {
                api.libraryApi.getLatestMedia(
                    userId = session.userUuid(),
                    includeItemTypes = listOf(BaseItemKind.MOVIE, BaseItemKind.EPISODE),
                    limit = LATEST_REQUEST_SIZE,
                    fields = LIST_FIELDS,
                    enableImageTypes = IMAGE_TYPES,
                ).content.mapNotNull { it.toMediaItem(session, libraryId = null) }.take(HOME_ROW_SIZE)
            }
            shelvesOf(
                ShelfKey.CONTINUE_WATCHING to resume.await(),
                ShelfKey.LATEST to latest.await()
            )
        }
    }

    /**
     * Asks Jellyfin how this box can play the item: sends what it decodes ([deviceProfile]) and
     * gets back, for the picked version, whether it can be played as it is and the URL of the
     * server's stream. Both are always offered (direct play and the server's HLS stream), the one
     * Jellyfin expects to work first.
     */
    override suspend fun possibleStreams(
        itemId: String,
        versionId: String?,
        audioId: String?,
        subtitleId: String?,
    ): ApiResult<List<PlaybackStream>> = run { session ->
        val api = apiForSession(session)
        val headers = mapOf("Authorization" to authorization(api, session))
        val (source, playSessionId) = playbackInfo(api, session, itemId, versionId, audioId, subtitleId, directPlay = true)
        val directPlay = source.directPlay(api, itemId, playSessionId, headers)
        // When the file plays as it is, Jellyfin offers nothing else: ask again without direct play
        // for its HLS stream too (repackaged, re-encoded only where it must), so it can be picked.
        val serverStream = source.serverStream(session, playSessionId, headers)
            ?: runCatching {
                val (hlsSource, hlsSession) = playbackInfo(api, session, itemId, versionId, audioId, subtitleId, directPlay = false)
                hlsSource.serverStream(session, hlsSession, headers)
            }.getOrNull()
        // Both, always, so either can be picked; whichever Jellyfin expects to work first (it plays first).
        if (source.supportsDirectPlay) listOfNotNull(directPlay, serverStream) else listOfNotNull(serverStream, directPlay)
    }

    /**
     * Jellyfin's plan for playing [itemId] on this box: the version's media source and the play
     * session. Without [directPlay], it plans a stream from the server even for a file the box
     * could play as it is.
     */
    private suspend fun playbackInfo(
        api: ApiClient,
        session: Session,
        itemId: String,
        versionId: String?,
        audioId: String?,
        subtitleId: String?,
        directPlay: Boolean,
    ): Pair<MediaSourceInfo, String?> {
        val info = api.mediaInfoApi.getPostedPlaybackInfo(
            itemId = itemId.toUUID(),
            data = PlaybackInfoDto(
                userId = session.userId?.toUUID(),
                mediaSourceId = versionId,
                audioStreamIndex = audioId?.toIntOrNull(),
                subtitleStreamIndex = subtitleId?.toIntOrNull(),
                deviceProfile = deviceProfile,
                maxStreamingBitrate = deviceProfile.maxStreamingBitrate,
                enableDirectPlay = directPlay,
                enableDirectStream = true,
                enableTranscoding = true,
                allowVideoStreamCopy = true,
                allowAudioStreamCopy = true,
            ),
        ).content
        val source = info.mediaSources.firstOrNull { source -> versionId == null || source.id == versionId }
            ?: throw ApiException(ApiError.NotFound("A version of $itemId"))
        return source to info.playSessionId
    }

    /**
     * The file as it is. Offered even when Jellyfin doesn't expect this box to play it (then it
     * comes after the server's stream): it's still the user's pick.
     */
    private fun MediaSourceInfo.directPlay(api: ApiClient, itemId: String, playSessionId: String?, headers: Map<String, String>) =
        PlaybackStream(
            method = PlayMethod.DIRECT_PLAY,
            format = StreamFormat.FILE,
            url = api.createUrl(
                "/Videos/{itemId}/stream",
                pathParameters = mapOf("itemId" to itemId),
                queryParameters = mapOf("static" to true, "mediaSourceId" to id, "playSessionId" to playSessionId, "tag" to eTag),
            ),
            headers = headers,
            container = container,
            playSessionId = playSessionId,
        )

    /**
     * The server's stream, when it gave one: repackaged if the file only needs that (it says it
     * supports direct stream), re-encoded otherwise. HLS when its protocol says so.
     */
    private fun MediaSourceInfo.serverStream(session: Session, playSessionId: String?, headers: Map<String, String>): PlaybackStream? {
        val path = transcodingUrl ?: return null
        return PlaybackStream(
            method = if (supportsDirectStream) PlayMethod.DIRECT_STREAM else PlayMethod.TRANSCODE,
            format = if (transcodingSubProtocol == MediaStreamProtocol.HLS) StreamFormat.HLS else StreamFormat.FILE,
            url = URI(session.baseUrl.trimEnd('/') + "/").resolve(path.trimStart('/')).toString(),
            headers = headers + requiredHttpHeaders.orEmpty().filterValues { it != null }.mapValues { it.value!! },
            container = transcodingContainer,
            playSessionId = playSessionId,
        )
    }

    /**
     * The SDK's own Authorization header, the same our API calls send (client, version, device id
     * and name, token), so Jellyfin sees the playback as this device.
     */
    private fun authorization(api: ApiClient, session: Session) = AuthorizationHeaderBuilder.buildHeader(
        clientName = api.clientInfo.name,
        clientVersion = api.clientInfo.version,
        deviceId = api.deviceInfo.id,
        deviceName = api.deviceInfo.name,
        accessToken = session.accessToken,
    )

    /**
     * [block] as the signed-in session, on the IO threads, failures as errors (see JellyfinClient.run).
     * A 401 also calls [onUnauthorized], so every call here can end a rejected session.
     */
    private suspend inline fun <T> run(crossinline block: suspend JellyfinClient.(Session) -> T): ApiResult<T> =
        client.run(sessionProvider, block).onUnauthorized(onUnauthorized)
}

/** The Jellyfin kind a library type holds: movies, or shows (series). */
private fun LibraryType.itemKind(): BaseItemKind = when (this) {
    LibraryType.MOVIES -> BaseItemKind.MOVIE
    LibraryType.SHOWS -> BaseItemKind.SERIES
}

/** Our [PlayMethod] as Jellyfin's, for playback reports. */
private fun PlayMethod.toJellyfin(): org.jellyfin.sdk.model.api.PlayMethod = when (this) {
    PlayMethod.DIRECT_PLAY -> org.jellyfin.sdk.model.api.PlayMethod.DIRECT_PLAY
    PlayMethod.DIRECT_STREAM -> org.jellyfin.sdk.model.api.PlayMethod.DIRECT_STREAM
    PlayMethod.TRANSCODE -> org.jellyfin.sdk.model.api.PlayMethod.TRANSCODE
}
