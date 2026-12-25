package gives.robert.lgtv.sdk.jellyfin

import android.content.Context
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiException
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.Artwork
import gives.robert.lgtv.sdk.api.library.Chapter
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.ExtraKind
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.Person
import gives.robert.lgtv.sdk.api.library.PersonKind
import gives.robert.lgtv.sdk.api.library.Ratings
import gives.robert.lgtv.sdk.api.library.RemoteTrailer
import gives.robert.lgtv.sdk.api.library.ExternalIds
import gives.robert.lgtv.sdk.api.library.UserData
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.server.SessionProvider
import gives.robert.lgtv.sdk.api.toUUID
import gives.robert.lgtv.sdk.api.user.UserProfile
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import org.jellyfin.sdk.Jellyfin
import org.jellyfin.sdk.api.client.ApiClient
import org.jellyfin.sdk.api.client.exception.InvalidContentException
import org.jellyfin.sdk.api.client.exception.InvalidStatusException
import org.jellyfin.sdk.api.client.exception.MissingBaseUrlException
import org.jellyfin.sdk.api.client.exception.SecureConnectionException
import org.jellyfin.sdk.api.client.exception.TimeoutException
import org.jellyfin.sdk.api.client.extensions.imageApi
import org.jellyfin.sdk.api.okhttp.OkHttpFactory
import org.jellyfin.sdk.createJellyfin
import org.jellyfin.sdk.model.ClientInfo
import org.jellyfin.sdk.model.DeviceInfo
import org.jellyfin.sdk.model.api.BaseItemDto
import org.jellyfin.sdk.model.api.BaseItemKind
import org.jellyfin.sdk.model.api.BaseItemPerson
import org.jellyfin.sdk.model.api.CodecProfile
import org.jellyfin.sdk.model.api.CodecType
import org.jellyfin.sdk.model.api.ExtraType
import org.jellyfin.sdk.model.api.ImageType
import org.jellyfin.sdk.model.api.ProfileCondition
import org.jellyfin.sdk.model.api.ProfileConditionType
import org.jellyfin.sdk.model.api.ProfileConditionValue
import org.jellyfin.sdk.model.api.UserDto
import java.util.UUID
import kotlin.math.roundToInt
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import org.jellyfin.sdk.model.api.PersonKind as JellyfinPersonKind

/**
 * The official Jellyfin SDK, shared by the Jellyfin APIs (server, library): one SDK
 * instance, plus the error mapping and model conversion they all use. Make one per app.
 */
class JellyfinClient(
    /** The Jellyfin SDK requires an Android context on Android (it throws without one). */
    context: Context,
    clientName: String = "Hour Glass TV",
    /** The app's version as Jellyfin's dashboard shows it; null: the installed app's. */
    clientVersion: String? = null,
    /** This TV's own id (one per install): Jellyfin keeps one sign-in per device id. */
    deviceId: String,
    /** This TV as Jellyfin's dashboard shows it ("Google TV Streamer"). */
    deviceName: String = "Android TV",
    /** The app's HTTP (core/network), so the SDK shares its pool and threads; null: the SDK's own. */
    okHttp: OkHttpClient? = null,
    /** Where SDK calls run (AppDispatchers.io). */
    internal val io: CoroutineDispatcher = Dispatchers.IO,
) {
    /** The signed-in client last made: kept until another server or token is asked for. */
    private var signedInApi: SignedInApi? = null

    /** For what isn't the SDK's: e.g. the device profile asks the audio output what it takes. */
    internal val appContext: Context = context.applicationContext

    internal val jellyfin: Jellyfin = createJellyfin {
        this.context = context.applicationContext
        clientInfo = ClientInfo(name = clientName, version = clientVersion ?: context.appVersion())
        deviceInfo = DeviceInfo(id = deviceId, name = deviceName)
        okHttp?.let { shared ->
            val factory = OkHttpFactory(shared)
            apiClientFactory = factory
            socketConnectionFactory = factory
        }
    }

    /** A client for [baseUrl], signed in when [accessToken] is set; the signed-in one is reused. */
    internal fun apiForSession(baseUrl: String, accessToken: String? = null): ApiClient {
        if (accessToken == null) return jellyfin.createApi(baseUrl = baseUrl)
        return synchronized(this) {
            val kept = signedInApi
            if (kept != null && kept.baseUrl == baseUrl && kept.accessToken == accessToken) {
                kept.api
            } else {
                val made = jellyfin.createApi(baseUrl = baseUrl, accessToken = accessToken)
                signedInApi = SignedInApi(baseUrl, accessToken, made)
                made
            }
        }
    }

    /** A client for [session]'s server, as its user. */
    internal fun apiForSession(session: Session): ApiClient =
        apiForSession(session.baseUrl, session.accessToken)

    /**
     * Runs one SDK call on the IO threads and turns any failure into an [ApiError]. [address] is
     * named in "unreachable" errors.
     *
     * IO matters: the SDK's OkHttp client reads the response body on whatever thread called it, so
     * a call from a presenter (main thread) threw NetworkOnMainThreadException on bigger replies.
     */
    internal suspend inline fun <T> call(
        address: String?,
        crossinline block: suspend () -> T
    ): ApiResult<T> = try {
        ApiResult.Content(withContext(io) { block() })
    } catch (exception: CancellationException) {
        throw exception
    } catch (exception: Exception) {
        ApiResult.Error(exception.toApiError(address))
    }

    /**
     * [block] as [sessions]'s current session: on the IO threads, any failure as an [ApiError]
     * (see [call]). The API classes each call it through their own `run { session -> … }`.
     */
    internal suspend inline fun <T> run(
        sessions: SessionProvider,
        crossinline block: suspend JellyfinClient.(Session) -> T,
    ): ApiResult<T> {
        val session = sessions()
        return call(session.baseUrl) { block(session) }
    }

    internal fun Throwable.toApiError(address: String?): ApiError = when (this) {
        is ApiException -> error
        is InvalidStatusException -> ApiError.fromStatus(status)
        is TimeoutException -> ApiError.Timeout(this)
        is SecureConnectionException -> ApiError.InsecureConnection(this)
        is InvalidContentException -> ApiError.InvalidResponse(this)
        is MissingBaseUrlException -> ApiError.NotConnected
        else -> ApiError.fromNetwork(this, address) ?: ApiError.Unknown(this)
    }

    /** Jellyfin user → [UserProfile]. The avatar URL needs no token (user images are public). */
    internal fun UserDto.toUserProfile(baseUrl: String) = UserProfile(
        id = id.toString(),
        name = name.orEmpty(),
        requiresPin = hasPassword ?: true,
        imageUrl = primaryImageTag?.let { tag ->
            apiForSession(baseUrl).imageApi.getUserImageUrl(
                userId = id,
                tag = tag
            )
        },
    )

    /**
     * Jellyfin item → [MediaItem]; null for kinds we don't show (music, folders, collections…),
     * so lists use `mapNotNull`. The metadata fields need [LIST_FIELDS] in the request; versions
     * come only with `mediaSources` (the full item, from `details`).
     */
    internal fun BaseItemDto.toMediaItem(session: Session, libraryId: String?): MediaItem? {
        val itemType = type.toItemType() ?: return null
        return MediaItem(
            id = id.toString(),
            name = name.orEmpty(),
            year = productionYear,
            type = itemType,
            sortName = sortName?.takeIf { it.isNotBlank() } ?: name.orEmpty(),
            seasonNumber = parentIndexNumber.takeIf { itemType == ItemType.EPISODE },
            episodeNumber = indexNumber.takeIf { itemType == ItemType.EPISODE },
            seriesId = seriesId?.toString()?.takeIf { itemType == ItemType.EPISODE },
            libraryId = libraryId,
            originalTitle = originalTitle?.takeIf { it.isNotBlank() && it != name },
            overview = overview?.takeIf { it.isNotBlank() },
            tagline = taglines?.firstOrNull { it.isNotBlank() },
            genres = genres.orEmpty(),
            officialRating = officialRating?.takeIf { it.isNotBlank() },
            // Community: 0–10. Critic: 0–100 (Rotten Tomatoes style).
            ratings = Ratings(community = communityRating, critic = criticRating?.roundToInt()),
            artwork = toArtwork(session.baseUrl),
            versions = mediaSources.orEmpty().map { it.toMediaVersion(session.baseUrl, id.toString()) },
            runtime = runTimeTicks?.ticksToDuration(),
            userData = userData?.let { data ->
                UserData(
                    played = data.played,
                    isFavorite = data.isFavorite,
                    resumePosition = data.playbackPositionTicks.takeIf { it > 0 }
                        ?.ticksToDuration(),
                )
            } ?: UserData.None,
            people = people.orEmpty().map { it.toPerson(session.baseUrl) },
            chapters = chapters.orEmpty().mapIndexed { index, chapter ->
                Chapter(
                    start = chapter.startPositionTicks.ticksToDuration(),
                    name = chapter.name?.takeIf { it.isNotBlank() },
                    imageUrl = chapter.imageTag?.let { "${session.baseUrl}/Items/$id/Images/Chapter/$index?tag=$it" },
                )
            },
            remoteTrailers = remoteTrailers.orEmpty().mapNotNull { trailer ->
                trailer.url?.takeIf { it.isNotBlank() }
                    ?.let { RemoteTrailer(url = it, name = trailer.name) }
            },
            externalIds = ExternalIds.fromProviders(providerIds.orEmpty()),
        )
    }

    /** A bonus video → [Extra]. [fallback] is its kind when the server doesn't say (local trailers). */
    internal fun BaseItemDto.toExtra(baseUrl: String, fallback: ExtraKind = ExtraKind.OTHER) =
        Extra(
            id = id.toString(),
            name = name.orEmpty(),
            kind = when (extraType) {
                ExtraType.TRAILER -> ExtraKind.TRAILER
                ExtraType.BEHIND_THE_SCENES -> ExtraKind.BEHIND_THE_SCENES
                ExtraType.FEATURETTE -> ExtraKind.FEATURETTE
                ExtraType.DELETED_SCENE -> ExtraKind.DELETED_SCENE
                ExtraType.INTERVIEW -> ExtraKind.INTERVIEW
                ExtraType.SCENE, ExtraType.SAMPLE -> ExtraKind.SCENE
                ExtraType.SHORT -> ExtraKind.SHORT
                ExtraType.CLIP -> ExtraKind.CLIP
                null -> fallback
                else -> ExtraKind.OTHER
            },
            runtime = runTimeTicks?.ticksToDuration(),
            artwork = toArtwork(baseUrl).asStill(),
        )

    /**
     * An extra's pictures with its own frame as the [Artwork.thumb]: a video's Primary is a
     * screenshot from it (in [Artwork.poster] here), where the backdrop is the movie's.
     */
    private fun Artwork.asStill(): Artwork = copy(thumb = poster ?: thumb)

    private fun BaseItemPerson.toPerson(baseUrl: String) = Person(
        id = id.toString(),
        name = name.orEmpty(),
        kind = when (type) {
            JellyfinPersonKind.ACTOR, JellyfinPersonKind.GUEST_STAR -> PersonKind.ACTOR
            JellyfinPersonKind.DIRECTOR -> PersonKind.DIRECTOR
            JellyfinPersonKind.WRITER -> PersonKind.WRITER
            JellyfinPersonKind.PRODUCER -> PersonKind.PRODUCER
            else -> PersonKind.OTHER
        },
        role = role?.takeIf { it.isNotBlank() },
        imageUrl = primaryImageTag?.let { "$baseUrl/Items/$id/Images/Primary?tag=$it" },
    )

    /** Jellyfin times are in ticks: 10,000 per millisecond. */
    private fun Long.ticksToDuration(): Duration = (this / 10_000).milliseconds

    /**
     * The item's pictures, see [Artwork]. A URL is only made when the server sent that picture's
     * tag, so there are no guessed URLs that 404 (a guessed "/Items/null/…" once gave a card no
     * picture). The tag also busts caches when the picture changes. Images need no token.
     */
    internal fun BaseItemDto.toArtwork(baseUrl: String): Artwork {
        fun url(itemId: UUID?, type: ImageType, tag: String?): String? =
            if (itemId == null || tag == null) null else "$baseUrl/Items/$itemId/Images/${type.serialName}?tag=$tag"

        val tags = imageTags.orEmpty()
        val own = url(id, ImageType.PRIMARY, tags[ImageType.PRIMARY])
        // An episode's own Primary is a 16:9 still, so its poster is the series'.
        val episode = type == BaseItemKind.EPISODE
        val posterTag = if (episode) seriesPrimaryImageTag else tags[ImageType.PRIMARY]
        return Artwork(
            poster = if (episode) url(seriesId, ImageType.PRIMARY, seriesPrimaryImageTag) else own,
            posterColor = posterTag?.let { imageBlurHashes?.get(ImageType.PRIMARY)?.get(it) }?.blurHashAverage(),
            backdrop = url(id, ImageType.BACKDROP, backdropImageTags?.firstOrNull())
                ?: url(
                    parentBackdropItemId,
                    ImageType.BACKDROP,
                    parentBackdropImageTags?.firstOrNull()
                ),
            thumb = url(id, ImageType.THUMB, tags[ImageType.THUMB])
                ?: (if (episode) own else null)
                ?: url(parentThumbItemId, ImageType.THUMB, parentThumbImageTag),
            logo = url(id, ImageType.LOGO, tags[ImageType.LOGO])
                ?: url(parentLogoItemId, ImageType.LOGO, parentLogoImageTag),
            banner = url(id, ImageType.BANNER, tags[ImageType.BANNER]),
        )
    }

    internal fun Session.userUuid(): UUID? = userId?.toUUID()

    /** The kinds we show; null for the rest (music, folders, collections, seasons…). */
    private fun BaseItemKind?.toItemType(): ItemType? = when (this) {
        BaseItemKind.MOVIE -> ItemType.MOVIE
        BaseItemKind.SERIES -> ItemType.SERIES
        BaseItemKind.EPISODE -> ItemType.EPISODE
        // Extras: local trailers are Trailers, special features plain Videos.
        BaseItemKind.TRAILER, BaseItemKind.VIDEO -> ItemType.VIDEO
        else -> null
    }

    private class SignedInApi(val baseUrl: String, val accessToken: String, val api: ApiClient)
}

/** The installed app's version name ("1.0" if Android doesn't say). */
private fun Context.appVersion(): String =
    runCatching { packageManager.getPackageInfo(packageName, 0).versionName }.getOrNull() ?: "1.0"
