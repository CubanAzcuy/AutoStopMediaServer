package gives.robert.lgtv.sdk.api.library

import kotlin.time.Duration

/**
 * A movie, show or episode. Lists (home shelves, library pages, search) fill everything except
 * [versions], which is heavy (every file and its tracks); [gives.robert.lgtv.sdk.api.library.LibraryApi.details]
 * fills that too, for the details screen and playback.
 */
data class MediaItem(
    val id: String,
    /** The title, in the server's display language. */
    val name: String,
    val year: Int?,
    val type: ItemType,
    val libraryId: String?,
    /**
     * The title A–Z lists sort by, without a leading "The / A / An" ("Batman" for "The Batman"):
     * its first letter is the item's letter in an A–Z index. The server's sort title when it has one.
     */
    val sortName: String = name,
    /** An episode's season (0 = specials). Null for anything else. */
    val seasonNumber: Int? = null,
    /** An episode's number in its season. Null for anything else. */
    val episodeNumber: Int? = null,
    /** An episode's show (its id). Null for anything else. */
    val seriesId: String? = null,
    /** The title in its original language, when it differs (e.g. "千と千尋の神隠し"). */
    val originalTitle: String? = null,
    /** The synopsis. */
    val overview: String? = null,
    /** The one-line hook ("In space no one can hear you scream."). */
    val tagline: String? = null,
    val genres: List<String> = emptyList(),
    /** The age rating as the server has it: an MPA rating ("PG-13", "R") or a TV one ("TV-MA"). */
    val officialRating: String? = null,
    val ratings: Ratings = Ratings.None,
    /** Its pictures (poster, backdrop, …): see [Artwork]. */
    val artwork: Artwork = Artwork.None,
    /** Every file / edition, with its video, audio and subtitle tracks. */
    val versions: List<MediaVersion> = emptyList(),
    /** How long it runs. */
    val runtime: Duration? = null,
    /** Watched, favourite, and where the user stopped. */
    val userData: UserData = UserData.None,
    /** Cast and crew, in the server's order (main cast first). Only from `details`. */
    val people: List<Person> = emptyList(),
    /** Chapters, in order. Only from `details`. */
    val chapters: List<Chapter> = emptyList(),
    /** Trailers hosted elsewhere (YouTube links). Only from `details`; on-server trailers are extras. */
    val remoteTrailers: List<RemoteTrailer> = emptyList(),
    /** Its TMDB / IMDb / TVDB ids, for other services (Trakt). */
    val externalIds: ExternalIds = ExternalIds.None,
)

/**
 * The best video across its versions: the highest resolution, HDR before SDR at the same one.
 * Null when there are no versions (a series, or a list result without them).
 */
val MediaItem.bestVideo: VideoTrack?
    get() = versions.mapNotNull { it.video }
        .minWithOrNull(compareBy<VideoTrack>({ it.resolution.ordinal }, { if (it.isHdr) 0 else 1 }))

/**
 * What the item is. [VIDEO]: any other video, a trailer, featurette or clip (an extra): it plays,
 * but has no page and isn't in lists. Music, folders and collections are left out of results.
 */
enum class ItemType { MOVIE, SERIES, EPISODE, VIDEO }

/**
 * Scores from the server's metadata, null when it has none.
 * [community]: the audience score, 0–10 (Jellyfin's community rating, Plex's audience rating).
 * [critic]: the critics' score, 0–100 (Rotten Tomatoes style).
 */
data class Ratings(val community: Float? = null, val critic: Int? = null) {
    companion object {
        val None = Ratings()
    }
}
