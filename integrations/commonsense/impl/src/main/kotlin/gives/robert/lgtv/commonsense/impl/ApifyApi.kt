package gives.robert.lgtv.commonsense.impl

import gives.robert.lgtv.network.ApiJson
import io.ktor.client.HttpClient
import io.ktor.client.call.body
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.request.parameter
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.HttpResponse
import io.ktor.http.ContentType
import io.ktor.http.contentType
import io.ktor.http.isSuccess
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonArray

/**
 * The Apify calls the Common Sense lookups need, typed: start the actor, read the run, read its
 * results, stop it. On the app's JSON API client ([http]); [token] goes in a header.
 */
internal class ApifyApi(private val token: String, private val http: HttpClient) {

    companion object {
        private const val BASE = "https://api.apify.com/v2"

        /** The Common Sense Media scraper the app uses (as in the Apify console). */
        const val ACTOR = "jungle_synthesizer~commonsensemedia-parental-content-rating-scraper"
    }

    /**
     * Starts the actor on [input] (titles to search for, or review pages to read) with [memoryMegabytes] (it charges per GB at the start). Apify
     * stops it after [timeoutSeconds] whatever it's doing, and it never costs more than [maxChargeUsd].
     */
    suspend fun startRun(input: CommonSenseInput, timeoutSeconds: Int, memoryMegabytes: Int, maxChargeUsd: Double): ApifyRun =
        checked(
            http.post("$BASE/actors/$ACTOR/runs") {
                authorized()
                parameter("timeout", timeoutSeconds)
                parameter("memory", memoryMegabytes)
                parameter("maxTotalChargeUsd", maxChargeUsd)
                contentType(ContentType.Application.Json)
                setBody(input)
            },
        ).body<ApifyEnvelope>().data

    suspend fun run(runId: String): ApifyRun =
        checked(http.get("$BASE/actor-runs/$runId") { authorized() }).body<ApifyEnvelope>().data

    /** What the run has found so far (the actor saves each review as it goes). */
    suspend fun results(datasetId: String): ApifyResults =
        readItems(
            checked(http.get("$BASE/datasets/$datasetId/items") {
                authorized()
                parameter("clean", true)
            }).body<JsonArray>(),
        )

    /** Stops the run: the actor doesn't always end by itself once it has everything. */
    suspend fun abort(runId: String) {
        checked(http.post("$BASE/actor-runs/$runId/abort") { authorized() })
    }

    private fun io.ktor.client.request.HttpRequestBuilder.authorized() = header("Authorization", "Bearer $token")

    private fun checked(response: HttpResponse): HttpResponse {
        check(response.status.isSuccess()) { "Apify said ${response.status.value} for ${response.call.request.url.encodedPath}" }
        return response
    }
}

/**
 * The actor's input: [titles] to search for, or [startUrls] (review pages) to read as they are;
 * it stops after [maxItems] reviews. Nulls are left out of the JSON.
 */
@Serializable
internal data class CommonSenseInput(
    val titles: List<String>? = null,
    val startUrls: List<StartUrl>? = null,
    val maxItems: Int,
) {
    companion object {
        fun search(titles: List<String>) = CommonSenseInput(titles = titles, maxItems = titles.size)
        fun pages(urls: List<String>) = CommonSenseInput(startUrls = urls.map(::StartUrl), maxItems = urls.size)
    }
}

@Serializable
internal data class StartUrl(val url: String)

@Serializable
internal data class ApifyEnvelope(val data: ApifyRun)

/** A run: READY, RUNNING, then SUCCEEDED, FAILED, TIMED-OUT or ABORTED. */
@Serializable
internal data class ApifyRun(val id: String, val status: String, val defaultDatasetId: String) {
    val isRunning: Boolean get() = status == "READY" || status == "RUNNING"
    val succeeded: Boolean get() = status == "SUCCEEDED"
}

/** The rows that could be read, and how many couldn't. */
internal data class ApifyResults(val items: List<CommonSenseItem>, val skipped: Int)

/** Reads [rows] one by one, so one odd row doesn't lose the rest; a row with no title is skipped too. */
internal fun readItems(rows: JsonArray): ApifyResults {
    val items = rows.mapNotNull { row ->
        runCatching { ApiJson.decodeFromJsonElement(CommonSenseItem.serializer(), row) }.getOrNull()?.takeIf { item -> item.title.isNotBlank() }
    }
    return ApifyResults(items, skipped = rows.size - items.size)
}

/** One review as the actor saves it. */
@Serializable
internal data class CommonSenseItem(
    val title: String = "",
    @SerialName("release_year") @Serializable(with = LenientIntSerializer::class) val releaseYear: Int? = null,
    @SerialName("media_type") val mediaType: String? = null,
    @SerialName("age_recommendation") @Serializable(with = LenientIntSerializer::class) val ageRecommendation: Int? = null,
    @SerialName("mpaa_esrb_rating") val officialRating: String? = null,
    @SerialName("csm_overall_rating") @Serializable(with = LenientIntSerializer::class) val overallRating: Int? = null,
    @SerialName("parents_say_rating") @Serializable(with = LenientIntSerializer::class) val parentsSay: Int? = null,
    @SerialName("kids_say_rating") @Serializable(with = LenientIntSerializer::class) val kidsSay: Int? = null,
    @SerialName("one_line_verdict") val verdict: String? = null,
    @SerialName("csm_url") val url: String? = null,
    @SerialName("matched_query") val matchedQuery: String? = null,
    @SerialName("content_domains")
    @Serializable(with = ContentDomainsSerializer::class)
    val contentDomains: Map<String, Int> = emptyMap(),
)
