package gives.robert.lgtv.network

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesTo
import dev.zacsweers.metro.Provides
import dev.zacsweers.metro.SingleIn
import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.plugins.contentnegotiation.ContentNegotiation
import io.ktor.serialization.kotlinx.json.json
import kotlinx.serialization.json.Json
import okhttp3.ConnectionPool
import okhttp3.Dispatcher
import okhttp3.OkHttpClient
import java.util.concurrent.TimeUnit

/**
 * The app's HTTP, owned by the app graph: one [OkHttpClient] (its connection pool and threads are
 * shared by every request in the app) and one Ktor [HttpClient] for JSON APIs on top of it.
 * Inject them; never build an OkHttpClient or open an HttpURLConnection anywhere else.
 * ```
 * @Inject class GeminiModel(http: HttpClient)          // JSON APIs: typed @Serializable bodies
 * @Inject class GemmaModel(okHttp: OkHttpClient)        // other settings: okHttp.newBuilder()…
 * ```
 * A client derived with `okHttp.newBuilder()` (other timeouts, its own certificate checks) still
 * shares the pool and threads. Code built outside the graph (Plex's client, Seerr, Trakt) takes
 * them as constructor parameters.
 *
 * Every request to the signed-in server that doesn't say who it's from gets [ServerAuth]'s
 * headers (pictures).
 */
@ContributesTo(AppScope::class)
interface NetworkProviders {

    companion object {
        /** Idle connections kept open across all hosts (the server, Gemini, images…). */
        private const val MAX_IDLE_CONNECTIONS = 10
        private const val KEEP_ALIVE_MINUTES = 5L

        /** Requests at once to one host (posters load many at a time). */
        private const val MAX_REQUESTS_PER_HOST = 10
        private const val CONNECT_TIMEOUT_SECONDS = 10L
        private const val READ_TIMEOUT_SECONDS = 30L
    }

    @Provides
    @SingleIn(AppScope::class)
    fun okHttp(serverAuth: ServerAuth): OkHttpClient = OkHttpClient.Builder()
        .addNetworkInterceptor(ServerAuthInterceptor(serverAuth))
        .connectionPool(ConnectionPool(MAX_IDLE_CONNECTIONS, KEEP_ALIVE_MINUTES, TimeUnit.MINUTES))
        .dispatcher(Dispatcher().apply { maxRequestsPerHost = MAX_REQUESTS_PER_HOST })
        .connectTimeout(CONNECT_TIMEOUT_SECONDS, TimeUnit.SECONDS)
        .readTimeout(READ_TIMEOUT_SECONDS, TimeUnit.SECONDS)
        .build()

    /** The one Ktor client for JSON APIs (servers, Seerr, Trakt, Gemini). */
    @Provides
    @SingleIn(AppScope::class)
    fun jsonApi(okHttp: OkHttpClient): HttpClient = jsonApiClient(okHttp)
}

/** JSON the way our APIs read it: unknown keys skipped, nulls left out when writing. */
val ApiJson: Json = Json {
    ignoreUnknownKeys = true
    explicitNulls = false
}

/** A call that may take longer than this says so itself: `post(url) { timeout { requestTimeoutMillis = … } }`. */
private const val API_REQUEST_TIMEOUT_MS = 15_000L

/** A Ktor client for JSON APIs on [okHttp]: [ApiJson] bodies both ways, a time limit per call. */
fun jsonApiClient(okHttp: OkHttpClient): HttpClient = HttpClient(OkHttp) {
    engine { preconfigured = okHttp }
    install(ContentNegotiation) { json(ApiJson) }
    install(HttpTimeout) { requestTimeoutMillis = API_REQUEST_TIMEOUT_MS }
}

/** A Ktor client for big files on [okHttp]: no limit on the whole download (it takes minutes), redirects followed. */
fun downloadClient(okHttp: OkHttpClient): HttpClient = HttpClient(OkHttp) {
    engine { preconfigured = okHttp }
    followRedirects = true
}
