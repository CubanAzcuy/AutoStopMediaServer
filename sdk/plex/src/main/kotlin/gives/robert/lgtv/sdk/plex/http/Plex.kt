package gives.robert.lgtv.sdk.plex.http

import gives.robert.lgtv.sdk.plex.http.operations.AuthenticationApi
import gives.robert.lgtv.sdk.plex.http.operations.LibraryApi
import gives.robert.lgtv.sdk.plex.http.operations.ResourcesApi
import gives.robert.lgtv.sdk.plex.http.operations.SearchApi
import gives.robert.lgtv.sdk.plex.http.operations.SystemApi
import gives.robert.lgtv.sdk.plex.http.operations.UserApi
import io.ktor.client.HttpClient
import io.ktor.client.request.HttpRequestBuilder
import io.ktor.client.request.accept
import io.ktor.client.request.header
import io.ktor.http.ContentType
import io.ktor.http.URLBuilder
import io.ktor.http.encodedPath

/** plex.tv endpoints (sign-in, the account). Server endpoints use the base URL passed to createApi. */
const val PLEX_TV_BASE = "https://plex.tv"

/** Identifies this app to Plex, like Jellyfin's ClientInfo / DeviceInfo. */
data class PlexClientInfo(
    val product: String,
    val version: String,
    val clientId: String,
    val platform: String,
    val device: String,
)

class PlexBuilder {
    var clientInfo: PlexClientInfo = PlexClientInfo(
        product = "Hour Glass TV",
        version = "1.0",
        // The app's old name, for good: Plex ties the sign-ins to it.
        clientId = "looking-glass-tv-android",
        platform = "Android TV",
        device = "Android TV",
    )
    var httpClient: HttpClient? = null
}

/** Entry point, mirroring Jellyfin's createJellyfin { }. */
fun createPlex(init: PlexBuilder.() -> Unit = {}): Plex {
    val builder = PlexBuilder().apply(init)
    return Plex(builder.clientInfo, checkNotNull(builder.httpClient) { "createPlex needs the app's httpClient" })
}

class Plex internal constructor(
    val clientInfo: PlexClientInfo,
    internal val http: HttpClient,
) {
    /** Mirrors Jellyfin.createApi(baseUrl, accessToken). baseUrl is the Plex Media Server; null for plex.tv-only calls. */
    fun createApi(baseUrl: String? = null, accessToken: String? = null): PlexApiClient =
        PlexApiClient(this, baseUrl?.trimEnd('/'), accessToken)
}

/** Typed API surface, grouped the same way as the Jellyfin SDK's ApiClient. */
class PlexApiClient internal constructor(
    internal val plex: Plex,
    val baseUrl: String?,
    val accessToken: String?,
) {
    val systemApi = SystemApi(this)
    val authenticationApi = AuthenticationApi(this)
    val userApi = UserApi(this)
    val libraryApi = LibraryApi(this)
    val searchApi = SearchApi(this)
    val resourcesApi = ResourcesApi(this)

    internal fun requireBaseUrl(): String =
        baseUrl ?: throw PlexException("This call needs a Plex Media Server base URL")

    /**
     * The headers every request to Plex carries: who's asking (this app, this device) and, signed
     * in, the token. For requests made outside this client, e.g. the video player's: the server
     * then sees playback as this device, the same as our API calls.
     */
    fun requestHeaders(): Map<String, String> {
        val info = plex.clientInfo
        return buildMap {
            put("X-Plex-Client-Identifier", info.clientId)
            put("X-Plex-Product", info.product)
            put("X-Plex-Version", info.version)
            put("X-Plex-Platform", info.platform)
            put("X-Plex-Device", info.device)
            accessToken?.let { put("X-Plex-Token", it) }
        }
    }

    /** The file at [partKey] (a Part's key, "/library/parts/…/file.mkv") as it is: direct play. */
    fun partUrl(partKey: String): String =
        URLBuilder(requireBaseUrl()).apply { encodedPath = partKey }.buildString()

    /**
     * The server's HLS stream of [ratingKey]'s [mediaIndex]th version: Plex copies the video and
     * audio when this device can play them and re-encodes what it can't. [audioStreamId] /
     * [subtitleStreamId]: the tracks to keep (Stream ids; null: the default audio, no subtitles).
     * [session]: a new id per playback, to stop or report on it later.
     */
    fun transcodeUrl(
        ratingKey: String,
        mediaIndex: Int,
        audioStreamId: String?,
        subtitleStreamId: String?,
        session: String,
    ): String = URLBuilder(requireBaseUrl()).apply {
        encodedPath = "/video/:/transcode/universal/start.m3u8"
        parameters.append("path", "/library/metadata/$ratingKey")
        parameters.append("mediaIndex", mediaIndex.toString())
        parameters.append("partIndex", "0")
        parameters.append("protocol", "hls")
        parameters.append("fastSeek", "1")
        parameters.append("copyts", "1")
        parameters.append("directPlay", "0")
        parameters.append("directStream", "1")
        parameters.append("directStreamAudio", "1")
        parameters.append("session", session)
        audioStreamId?.let { parameters.append("audioStreamID", it) }
        if (subtitleStreamId != null) {
            parameters.append("subtitleStreamID", subtitleStreamId)
            parameters.append("subtitles", "auto")
        } else {
            parameters.append("subtitles", "none")
        }
    }.buildString()

    internal fun HttpRequestBuilder.plexHeaders() {
        requestHeaders().forEach { (name, value) -> header(name, value) }
        accept(ContentType.Application.Json)
    }
}

/** Same shape as Jellyfin's Response<T>: the parsed body plus the HTTP status. */
data class Response<T>(val content: T, val status: Int)

fun <A, B> Response<A>.map(transform: (A) -> B): Response<B> = Response(transform(content), status)

/** [status] is the HTTP status when Plex answered with a non-2xx code, else null. */
class PlexException(message: String, cause: Throwable? = null, val status: Int? = null) : Exception(message, cause)
