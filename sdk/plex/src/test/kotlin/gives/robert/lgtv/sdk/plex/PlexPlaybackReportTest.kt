package gives.robert.lgtv.sdk.plex

import gives.robert.lgtv.network.jsonApiClient
import gives.robert.lgtv.sdk.api.library.PlayMethod
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.StreamFormat
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.plex.http.createPlex
import kotlin.time.Duration.Companion.minutes
import kotlinx.coroutines.runBlocking
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Test

class PlexPlaybackReportTest {

    /** The path and `session` of every request, each answered with an empty OK: nothing is sent. */
    private val requests = mutableListOf<Pair<String, String?>>()

    private val http = OkHttpClient.Builder()
        .addInterceptor { chain ->
            val request = chain.request()
            requests += request.url.encodedPath to request.url.queryParameter("session")
            Response.Builder().request(request).protocol(Protocol.HTTP_1_1).code(200).message("OK")
                .body("".toResponseBody("text/plain".toMediaType())).build()
        }
        .build()

    private val library = PlexLibraryApi(
        PlexClient(createPlex { httpClient = jsonApiClient(http) }),
        sessionProvider = { Session(baseUrl = "http://plex.example:32400", accessToken = "token-placeholder", user = null) },
        onUnauthorized = {},
    )

    @Test
    fun stoppingAServerStreamStopsItsTranscode() = runBlocking {
        library.reportPlayback(report(PlaybackEvent.PROGRESS, PlayMethod.TRANSCODE))
        library.reportPlayback(report(PlaybackEvent.STOPPED, PlayMethod.TRANSCODE))

        assertEquals(
            listOf("/:/timeline" to null, "/video/:/transcode/universal/stop" to "play-1", "/:/timeline" to null),
            requests,
        )
    }

    @Test
    fun aDirectlyPlayedFileHasNoTranscodeToStop() = runBlocking {
        library.reportPlayback(report(PlaybackEvent.STOPPED, PlayMethod.DIRECT_PLAY))

        assertEquals(listOf<Pair<String, String?>>("/:/timeline" to null), requests)
    }

    private fun report(event: PlaybackEvent, method: PlayMethod) = PlaybackReport(
        itemId = "1", event = event, position = 1.minutes, duration = 90.minutes, paused = false,
        stream = PlaybackStream(method, StreamFormat.HLS, "http://plex.example/stream", playSessionId = "play-1"),
        versionId = null, audioId = null, subtitleId = null,
    )
}
