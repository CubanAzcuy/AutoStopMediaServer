package gives.robert.lgtv.trakt.impl

import gives.robert.lgtv.trakt.api.ScrobbleAction
import gives.robert.lgtv.trakt.api.TraktIds
import gives.robert.lgtv.trakt.api.TraktMedia
import gives.robert.lgtv.trakt.api.TraktWatched
import io.ktor.client.HttpClient
import io.ktor.client.call.body
import io.ktor.client.request.HttpRequestBuilder
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.request.parameter
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.HttpResponse
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.contentType
import io.ktor.http.isSuccess
import kotlinx.coroutines.CancellationException

/**
 * Trakt client: device-code sign-in (the TV shows a code, the user approves it on their phone),
 * scrobbling, and watch history. [clientId] comes from the Trakt API app registration;
 * [clientSecret] only from an older app that has one (new apps get none, and it isn't sent then).
 */
class TraktClient(
    private val clientId: String,
    private val clientSecret: String?,
    /** The app's JSON API client (core/network). */
    private val http: HttpClient,
) : TraktApi {

    companion object {
        private const val BASE = "https://api.trakt.tv"

        /** Said when a list comes in pages. */
        private const val PAGE_COUNT_HEADER = "X-Pagination-Page-Count"
    }

    override val configured: Boolean = clientId.isNotBlank()

    /** Sent only when the app has one. */
    private val secret: String? = clientSecret?.takeIf { it.isNotBlank() }

    override suspend fun startDeviceAuth(): TraktDeviceCode = call {
        val response: DeviceCodeResponse = checked(http.post("$BASE/oauth/device/code") {
            jsonHeaders()
            setBody(DeviceCodeRequest(clientId))
        }).body()
        TraktDeviceCode(
            deviceCode = response.deviceCode,
            userCode = response.userCode,
            verificationUrl = response.verificationUrl,
            intervalSeconds = response.interval,
            expiresInSeconds = response.expiresIn,
        )
    }

    /**
     * Step 2: poll every [TraktDeviceCode.intervalSeconds]. Returns null while the user
     * has not approved yet. Throws [TraktException] if the code was denied or expired.
     */
    override suspend fun pollDeviceAuth(code: TraktDeviceCode): TraktTokens? = call {
        val response = http.post("$BASE/oauth/device/token") {
            jsonHeaders()
            setBody(DeviceTokenRequest(code.deviceCode, clientId, secret))
        }
        when (val poll = devicePollOf(response.status.value)) {
            DevicePoll.Approved -> response.body<TokenResponse>().toTokens()
            DevicePoll.Pending -> null
            DevicePoll.SlowDown -> throw TraktSlowDownException()
            is DevicePoll.Failed -> throw TraktException(poll.message)
        }
    }

    override suspend fun refresh(refreshToken: String): TraktTokens = call {
        val response = http.post("$BASE/oauth/token") {
            jsonHeaders()
            setBody(RefreshRequest(refreshToken, clientId, secret))
        }
        if (!response.status.isSuccess() && isRevokedGrant(response.status.value, response.bodyAsText())) throw TraktRevokedException()
        checked(response).body<TokenResponse>().toTokens()
    }

    override suspend fun username(accessToken: String): String = call {
        checked(http.get("$BASE/users/settings") { authed(accessToken) }).body<SettingsResponse>().user.username
    }

    override suspend fun scrobble(accessToken: String, action: ScrobbleAction, media: TraktMedia, progressPercent: Double) = call {
        checked(http.post("$BASE/scrobble/${action.path}") {
            authed(accessToken)
            setBody(media.toScrobbleBody(progressPercent))
        })
        Unit
    }

    override suspend fun addToHistory(accessToken: String, media: List<TraktMedia>) = call {
        checked(http.post("$BASE/sync/history") {
            authed(accessToken)
            setBody(media.toHistoryBody())
        })
        Unit
    }

    override suspend fun removeFromHistory(accessToken: String, media: List<TraktMedia>) = call {
        checked(http.post("$BASE/sync/history/remove") {
            authed(accessToken)
            setBody(media.toHistoryBody())
        })
        Unit
    }

    override suspend fun watched(accessToken: String): TraktWatched = call {
        val movies = allPages<WatchedMovieJson>("$BASE/sync/watched/movies", accessToken)
        val shows = allPages<WatchedShowJson>("$BASE/sync/watched/shows", accessToken)
        TraktWatched(
            movies = movies.map { watched -> watched.movie.ids.toIds() },
            episodes = shows.flatMap { watched ->
                val show = watched.show.ids.toIds()
                watched.seasons.flatMap { season -> season.episodes.map { episode -> TraktMedia.Episode(show, season.number, episode.number) } }
            },
        )
    }

    // ── Helpers ────────────────────────────────────────────────────────────────────────────────

    /** The whole list at [url]: the first answer, and the other pages when it says there are more. */
    private suspend inline fun <reified T> allPages(url: String, accessToken: String): List<T> {
        val first = checked(http.get(url) { authed(accessToken) })
        val items = first.body<List<T>>().toMutableList()
        for (page in 2..pageCountOf(first.headers[PAGE_COUNT_HEADER])) {
            items += checked(http.get(url) {
                authed(accessToken)
                parameter("page", page)
            }).body<List<T>>()
        }
        return items
    }

    private fun HttpRequestBuilder.jsonHeaders() {
        contentType(ContentType.Application.Json)
        header("trakt-api-version", "2")
        header("trakt-api-key", clientId)
    }

    private fun HttpRequestBuilder.authed(accessToken: String) {
        jsonHeaders()
        header("Authorization", "Bearer $accessToken")
    }

    private fun checked(response: HttpResponse): HttpResponse {
        if (!response.status.isSuccess()) throw TraktException("Trakt returned ${response.status.value}")
        return response
    }

    private fun TokenResponse.toTokens() = TraktTokens(accessToken, refreshToken, expiresIn)

    private fun TraktIds.toJson() = IdsJson(tmdb, imdb, tvdb)

    private fun IdsJson.toIds() = TraktIds(tmdb, imdb, tvdb)

    private fun TraktMedia.toScrobbleBody(progress: Double): ScrobbleBody = when (this) {
        is TraktMedia.Movie -> ScrobbleBody(movie = RefJson(ids.toJson()), progress = progress)
        is TraktMedia.Episode -> ScrobbleBody(show = RefJson(show.toJson()), episode = EpisodeNumberJson(season, number), progress = progress)
    }

    private fun List<TraktMedia>.toHistoryBody(): HistoryBody {
        val movies = filterIsInstance<TraktMedia.Movie>().map { movie -> RefJson(movie.ids.toJson()) }
        val shows = filterIsInstance<TraktMedia.Episode>()
            .groupBy { episode -> episode.show }
            .map { (show, episodes) ->
                ShowRefJson(
                    ids = show.toJson(),
                    seasons = episodes.groupBy { episode -> episode.season }.map { (season, inSeason) ->
                        SeasonRefJson(season, inSeason.map { episode -> EpisodeRefJson(episode.number) })
                    },
                )
            }
        return HistoryBody(movies = movies, shows = shows)
    }

    private inline fun <T> call(block: () -> T): T = try {
        block()
    } catch (exception: CancellationException) {
        throw exception
    } catch (exception: TraktException) {
        throw exception
    } catch (exception: Exception) {
        throw TraktException("Trakt request failed: ${exception.message}", exception)
    }
}
