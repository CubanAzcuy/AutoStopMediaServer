package gives.robert.lgtv.sdk.api.library

import gives.robert.lgtv.sdk.api.ApiResult

/**
 * Browsing what's on the server. Bound to a session (no Session parameters). Only movies, shows and
 * episodes come back: music, folders and collections are left out.
 */
interface LibraryApi {
    /** The movie and show libraries. */
    suspend fun libraries(): ApiResult<List<Library>>

    suspend fun items(library: Library, startIndex: Int, limit: Int): ApiResult<List<MediaItem>>

    suspend fun search(query: String): ApiResult<List<MediaItem>>

    /**
     * One item with everything: its metadata plus [MediaItem.versions] (every file / edition, with
     * its video, audio and subtitle tracks and their ids for playback). For the details screen.
     */
    suspend fun details(itemId: String): ApiResult<MediaItem>

    /** Items like this one ("More like this"), best match first. */
    suspend fun similar(itemId: String, limit: Int = 20): ApiResult<List<MediaItem>>

    /** Its bonus videos on the server: trailers, featurettes, deleted scenes… */
    suspend fun extras(itemId: String): ApiResult<List<Extra>>

    /** Every episode of the show [seriesId], season by season (specials are season 0). */
    suspend fun episodes(seriesId: String): ApiResult<List<MediaItem>>

    /** The episode after [episodeId] in its show (into the next season), or null after the last. */
    suspend fun nextEpisode(episodeId: String): ApiResult<MediaItem?>

    /** The episode before [episodeId] in its show (back into the season before), or null before the first. */
    suspend fun previousEpisode(episodeId: String): ApiResult<MediaItem?>

    /** Marks it watched (or not) for the signed-in user. */
    suspend fun setPlayed(itemId: String, played: Boolean): ApiResult<Unit>

    /** Adds it to (or removes it from) the signed-in user's favourites. Not every server has them. */
    suspend fun setFavorite(itemId: String, favorite: Boolean): ApiResult<Unit>

    /**
     * The ways [itemId] can be played on this box, best first: direct play if it can, then the
     * server's repackaged or transcoded stream. [versionId] picks the file (a [MediaItem.versions]
     * id; null: the first); [audioId] / [subtitleId] the tracks a transcode should keep (track
     * ids from that version; null: the server's default audio, no subtitles). Empty: nothing works.
     */
    suspend fun possibleStreams(
        itemId: String,
        versionId: String?,
        audioId: String? = null,
        subtitleId: String? = null,
    ): ApiResult<List<PlaybackStream>>

    /**
     * The home screen's shelves, fetched together (in parallel). All or nothing: if any shelf
     * fails the whole call is an error (so a 401 is still seen). See [Shelves].
     */
    suspend fun fetchHome(): ApiResult<Shelves>

    /**
     * Everything of one kind (all movies, or all shows) across the user's libraries of that kind,
     * A–Z by sort title. For the Movies and Shows tabs.
     */
    suspend fun fetchAll(type: LibraryType): ApiResult<List<MediaItem>>

    /** The user's favourite movies and shows. A server without favourites (Plex) says NotSupported. */
    suspend fun favorites(): ApiResult<List<MediaItem>>

    /** Up to [count] items of [type] picked at random from the user's libraries (Home's spotlight). */
    suspend fun randomItems(type: LibraryType, count: Int): ApiResult<List<MediaItem>>

    /** Up to [count] episodes picked at random from the user's shows (a sub account Home's TV row). */
    suspend fun randomEpisodes(count: Int): ApiResult<List<MediaItem>>

    /** Tells the server where playback is, so it keeps the resume point (see [PlaybackReport]). */
    suspend fun reportPlayback(report: PlaybackReport): ApiResult<Unit>
}
