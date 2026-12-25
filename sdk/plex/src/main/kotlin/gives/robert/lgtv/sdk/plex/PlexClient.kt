package gives.robert.lgtv.sdk.plex

import android.util.Log
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiException
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.Artwork
import gives.robert.lgtv.sdk.api.library.Chapter
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.ExtraKind
import gives.robert.lgtv.sdk.api.library.ExternalIds
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.Person
import gives.robert.lgtv.sdk.api.library.PersonKind
import gives.robert.lgtv.sdk.api.library.Ratings
import gives.robert.lgtv.sdk.api.library.UserData
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.server.SessionProvider
import gives.robert.lgtv.sdk.api.user.UserProfile
import gives.robert.lgtv.sdk.plex.http.Plex
import gives.robert.lgtv.sdk.plex.http.PlexAccount
import gives.robert.lgtv.sdk.plex.http.PlexException
import gives.robert.lgtv.sdk.plex.http.PlexMetadata
import gives.robert.lgtv.sdk.plex.http.PlexPerson
import gives.robert.lgtv.sdk.plex.http.PlexUltraBlurColors
import gives.robert.lgtv.sdk.plex.http.createPlex
import kotlinx.coroutines.CancellationException
import kotlin.math.roundToInt
import kotlin.time.Duration.Companion.milliseconds

/**
 * Our Plex client (sdk/plex), shared by the Plex APIs (server, library): one client,
 * plus the error mapping and model conversion they all use. Make one per app.
 */
class PlexClient(internal val plex: Plex) {

    companion object {
        internal const val TAG = "PlexClient"

        /** "The ", "A ", "An " at the start of a title (Plex's sort titles usually drop it already). */
        private val LEADING_ARTICLE = Regex("^(the|a|an)\\s+", RegexOption.IGNORE_CASE)
    }

    /** A client for [session]'s server, as its user. */
    internal fun server(session: Session) = plex.createApi(baseUrl = session.baseUrl, accessToken = session.accessToken)

    /** Runs one Plex call and turns any failure into an [ApiError]. [address] is named in "unreachable" errors. */
    internal inline fun <T> call(address: String?, block: () -> T): ApiResult<T> = try {
        ApiResult.Content(block())
    } catch (exception: CancellationException) {
        throw exception
    } catch (exception: Exception) {
        // Why a Plex call failed (no token in it: the token travels in a header, not the URL).
        Log.w(TAG, "Plex call failed", exception)
        ApiResult.Error(exception.toApiError(address))
    }

    /**
     * [block] as [sessions]'s current session, any failure as an [ApiError] (see [call]). [address]
     * is named in "unreachable" errors: the session's server unless the call goes elsewhere
     * (plex.tv). The API classes each call it through their own `run { session -> … }`.
     */
    internal suspend inline fun <T> run(
        sessions: SessionProvider,
        address: String? = null,
        crossinline block: suspend PlexClient.(Session) -> T,
    ): ApiResult<T> {
        val session = sessions()
        return call(address ?: session.baseUrl) { block(session) }
    }

    internal fun Throwable.toApiError(address: String?): ApiError {
        if (this is ApiException) return error
        val status = (this as? PlexException)?.status
        if (status != null) return ApiError.fromStatus(status)
        return ApiError.fromNetwork(this, address) ?: ApiError.Unknown(this)
    }

    /** The signed-in account is already through any PIN, so [UserProfile.requiresPin] is false. */
    internal fun PlexAccount.toUserProfile() = UserProfile(
        id = id.toString(),
        name = title ?: username ?: "",
        requiresPin = false,
        imageUrl = thumb,
    )

    /**
     * Plex item → [MediaItem]; null for kinds we don't show (music, photos, collections…), so lists
     * use `mapNotNull`. Versions come from its Media list, which only the full item (`details`) has
     * with streams.
     */
    internal fun PlexMetadata.toMediaItem(session: Session, libraryId: String?): MediaItem? {
        val itemType = type.toItemType() ?: return null
        if (ratingKey.isBlank()) return null
        return MediaItem(
            id = ratingKey,
            name = title,
            year = year,
            type = itemType,
            libraryId = libraryId,
            sortName = (titleSort?.takeIf { it.isNotBlank() } ?: title).replace(LEADING_ARTICLE, ""),
            seasonNumber = parentIndex.takeIf { itemType == ItemType.EPISODE },
            episodeNumber = index.takeIf { itemType == ItemType.EPISODE },
            seriesId = grandparentRatingKey.takeIf { itemType == ItemType.EPISODE },
            originalTitle = originalTitle?.takeIf { it.isNotBlank() && it != title },
            overview = summary?.takeIf { it.isNotBlank() },
            tagline = tagline?.takeIf { it.isNotBlank() },
            genres = genres.map { it.tag }.filter { it.isNotBlank() },
            officialRating = contentRating?.takeIf { it.isNotBlank() },
            // Plex scores are both 0–10; critic goes to 0–100 to match Jellyfin.
            ratings = Ratings(community = audienceRating, critic = rating?.let { (it * 10).roundToInt() }),
            artwork = toArtwork(session),
            versions = media.map { it.toMediaVersion(fileUrl = server(session)::partUrl) },
            runtime = duration?.milliseconds,
            userData = UserData(
                played = (viewCount ?: 0) > 0,
                resumePosition = viewOffset?.takeIf { it > 0 }?.milliseconds,
            ),
            // Main cast first, then the crew.
            people = roles.toPeople(session, PersonKind.ACTOR) +
                directors.toPeople(session, PersonKind.DIRECTOR) +
                writers.toPeople(session, PersonKind.WRITER) +
                producers.toPeople(session, PersonKind.PRODUCER),
            chapters = chapters.map { chapter ->
                Chapter(
                    start = chapter.startTimeOffset.milliseconds,
                    name = chapter.tag?.takeIf { it.isNotBlank() },
                    imageUrl = session.imageUrl(chapter.thumb),
                )
            },
            externalIds = ExternalIds.fromGuids(guids.map { guid -> guid.id }),
        )
    }

    /** An extra (Plex metadata with an extraType) → [Extra]; null without an id. */
    internal fun PlexMetadata.toExtra(session: Session): Extra? = if (ratingKey.isBlank()) null else Extra(
        id = ratingKey,
        name = title,
        kind = when (extraType) {
            1 -> ExtraKind.TRAILER
            2 -> ExtraKind.DELETED_SCENE
            3 -> ExtraKind.INTERVIEW
            5 -> ExtraKind.BEHIND_THE_SCENES
            6 -> ExtraKind.SCENE
            10 -> ExtraKind.FEATURETTE
            11 -> ExtraKind.SHORT
            else -> ExtraKind.OTHER
        },
        runtime = duration?.milliseconds,
        // Its own thumb is a frame from the video: the card's picture (the backdrop is the movie's).
        artwork = toArtwork(session).let { artwork -> artwork.copy(thumb = artwork.poster ?: artwork.thumb) },
    )

    private fun List<PlexPerson>.toPeople(session: Session, kind: PersonKind): List<Person> =
        filter { person -> person.tag.isNotBlank() }.map { person -> person.toPerson(session, kind) }

    private fun PlexPerson.toPerson(session: Session, kind: PersonKind) = Person(
        id = id?.toString() ?: tag,
        name = tag,
        kind = kind,
        role = role?.takeIf { it.isNotBlank() },
        imageUrl = session.imageUrl(thumb),
    )

    /**
     * A Plex image path (or full URL, as people's photos often are) as a loadable URL. No token in
     * it: the shared HTTP client adds it as a header for the signed-in server (core/network's
     * ServerAuth).
     */
    private fun Session.imageUrl(path: String?): String? = when {
        path.isNullOrBlank() -> null
        path.startsWith("http://", ignoreCase = true) || path.startsWith("https://", ignoreCase = true) -> path
        else -> "${baseUrl.trimEnd('/')}/${path.trimStart('/')}"
    }

    /** The item's pictures, see [Artwork]. */
    internal fun PlexMetadata.toArtwork(session: Session): Artwork {
        // An episode's thumb is a 16:9 still, so its poster is the show's.
        val episode = type == "episode"
        return Artwork(
            poster = session.imageUrl(if (episode) grandparentThumb else thumb),
            backdrop = session.imageUrl(art ?: grandparentArt),
            thumb = session.imageUrl(if (episode) thumb else null),
            logo = session.imageUrl(images.firstOrNull { it.type == "clearLogo" }?.url),
            banner = session.imageUrl(banner),
            posterColor = ultraBlurColors?.average(),
        )
    }

    /** The four corner colours averaged (0xRRGGBB); null if the server sent none. */
    private fun PlexUltraBlurColors.average(): Int? {
        val colors = listOfNotNull(topLeft, topRight, bottomLeft, bottomRight).mapNotNull { it.removePrefix("#").toIntOrNull(16) }
        if (colors.isEmpty()) return null
        fun channel(shift: Int) = colors.sumOf { (it shr shift) and 0xFF } / colors.size
        return (channel(16) shl 16) or (channel(8) shl 8) or channel(0)
    }

    /** Movie and show libraries; null for the rest (music, photos…). */
    internal fun String.toLibraryType(): LibraryType? = when (this) {
        "movie" -> LibraryType.MOVIES
        "show" -> LibraryType.SHOWS
        else -> null
    }

    /** The kinds we show; null for the rest. */
    private fun String?.toItemType(): ItemType? = when (this) {
        "movie" -> ItemType.MOVIE
        "show" -> ItemType.SERIES
        "episode" -> ItemType.EPISODE
        // Extras (trailers, featurettes…) are clips.
        "clip", "trailer" -> ItemType.VIDEO
        else -> null
    }
}
