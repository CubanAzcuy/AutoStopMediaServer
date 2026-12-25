package gives.robert.lgtv.sdk.plex.http

import io.ktor.client.call.body
import io.ktor.client.request.HttpRequestBuilder
import io.ktor.client.request.get
import io.ktor.client.request.post
import io.ktor.client.statement.HttpResponse
import io.ktor.http.isSuccess
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// Server endpoints wrap their payload in "MediaContainer"; plex.tv endpoints do not.
@Serializable
internal data class PlexEnvelope<T>(@SerialName("MediaContainer") val mediaContainer: T)

internal suspend inline fun <reified T> PlexApiClient.fetch(
    url: String,
    crossinline block: HttpRequestBuilder.() -> Unit = {},
): Response<T> {
    val response = plex.http.get(url) {
        plexHeaders()
        block()
    }
    checkSuccess(response)
    return Response(response.body(), response.status.value)
}

internal suspend inline fun <reified T> PlexApiClient.send(
    url: String,
    crossinline block: HttpRequestBuilder.() -> Unit = {},
): Response<T> {
    val response = plex.http.post(url) {
        plexHeaders()
        block()
    }
    checkSuccess(response)
    return Response(response.body(), response.status.value)
}

internal suspend inline fun <reified T> PlexApiClient.fetchContainer(
    url: String,
    crossinline block: HttpRequestBuilder.() -> Unit = {},
): Response<T> = fetch<PlexEnvelope<T>>(url, block).map { it.mediaContainer }

internal fun checkSuccess(response: HttpResponse) {
    if (!response.status.isSuccess()) {
        throw PlexException(
            "Plex returned ${response.status.value} for ${response.call.request.url.encodedPath}",
            status = response.status.value,
        )
    }
}
