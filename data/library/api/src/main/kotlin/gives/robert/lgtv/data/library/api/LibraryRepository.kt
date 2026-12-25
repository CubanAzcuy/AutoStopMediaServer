package gives.robert.lgtv.data.library.api

import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.Shelves
import gives.robert.lgtv.sdk.api.library.MediaItem

/**
 * What the account last picked for a title: the version ([versionId]: the file, its quality), the
 * audio ([audioId], and [audioLanguage] to find it in another version) and subtitles
 * ([subtitleId]; null: off; [subtitleLanguage] likewise).
 */
data class ItemChoice(
    val versionId: String?,
    val audioId: String?,
    val audioLanguage: String?,
    val subtitleId: String?,
    val subtitleLanguage: String?,
)

/**
 * The signed-in account's library: what the server has, as this account may see it. Presenters
 * call this and nothing else for titles (the server's LibraryApi is the repository's own). Every
 * list goes through the same rules, for every account:
 * - the age limit (none: everything is kept);
 * - this account's own watching (a sub account's resume points are kept on this TV);
 * - the time left (an untimed account: everything fits);
 * - favourites and picks, kept per account on this TV.
 * A sub account's titles also come without links out of the app (remote trailers).
 */
interface LibraryRepository {
    /** Home's shelves, fetched together; all or nothing (see [Shelves]). */
    suspend fun fetchHome(): ApiResult<Shelves>

    /** Every movie (or every show), A–Z. The owner's lists are saved for Common Sense too. */
    suspend fun fetchAll(type: LibraryType): ApiResult<List<MediaItem>>

    /** This account's favourites, newest first. */
    suspend fun favorites(): ApiResult<List<MediaItem>>

    /** Up to [count] titles of [type] at random (Home's spotlight). */
    suspend fun randomItems(type: LibraryType, count: Int): ApiResult<List<MediaItem>>

    /** Up to [count] episodes at random (a sub account Home's TV row). */
    suspend fun randomEpisodes(count: Int): ApiResult<List<MediaItem>>

    suspend fun search(query: String): ApiResult<List<MediaItem>>

    /** One title with everything (versions, tracks). Opening one counts as picking something. */
    suspend fun details(itemId: String): ApiResult<MediaItem>

    /** Titles like this one, best match first. */
    suspend fun similar(itemId: String, limit: Int = 20): ApiResult<List<MediaItem>>

    /** Its trailers and other bonus videos (none for an age-limited account: they aren't rated). */
    suspend fun extras(itemId: String): ApiResult<List<Extra>>

    /** Every episode of the show [seriesId], season by season. */
    suspend fun episodes(seriesId: String): ApiResult<List<MediaItem>>

    /** The episode after [episodeId], or null after the last (or when it isn't allowed, or doesn't fit the time left). */
    suspend fun nextEpisode(episodeId: String): ApiResult<MediaItem?>

    /**
     * The episode before [episodeId], or null before the first (or when it isn't allowed). Not
     * limited by time: the player checks the time when the user asks for it.
     */
    suspend fun previousEpisode(episodeId: String): ApiResult<MediaItem?>

    /** The ways to play [itemId] on this box, best first (see LibraryApi.possibleStreams). */
    suspend fun possibleStreams(
        itemId: String,
        versionId: String?,
        audioId: String? = null,
        subtitleId: String? = null,
    ): ApiResult<List<PlaybackStream>>

    /** Marks it watched (or not) for this account. */
    suspend fun setPlayed(itemId: String, played: Boolean): ApiResult<Unit>

    /** Adds it to (or removes it from) this account's favourites, on this TV. */
    suspend fun setFavorite(itemId: String, favorite: Boolean): ApiResult<Unit>

    /**
     * Where playback is (the resume point, the watch clock). Sent in the background, in the
     * session's scope, not the screen's: the stopped report still goes as the player closes.
     */
    fun reportPlayback(report: PlaybackReport)

    /** What this account last picked for [itemId]; null if nothing yet. */
    suspend fun choice(itemId: String): ItemChoice?

    suspend fun saveChoice(itemId: String, choice: ItemChoice)

    /** Up to [limit] titles this account has watched more than once (on this TV), most recent first. */
    suspend fun rewatched(limit: Int): List<MediaItem>

    /** The titles started in this sign-in (by id), from anywhere: the grid swaps them for new ones. */
    val playedThisSignIn: Set<String>
}
