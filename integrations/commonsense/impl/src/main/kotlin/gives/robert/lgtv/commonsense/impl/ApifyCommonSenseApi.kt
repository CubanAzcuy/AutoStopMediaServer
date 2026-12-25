package gives.robert.lgtv.commonsense.impl

import android.util.Log
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.commonsense.api.CommonSenseApi
import gives.robert.lgtv.commonsense.api.CommonSenseLookup
import gives.robert.lgtv.commonsense.api.CommonSenseMatch
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.commonsense.api.ContentArea
import gives.robert.lgtv.commonsense.api.LookupProgress
import gives.robert.lgtv.commonsense.api.LookupState
import io.ktor.client.HttpClient
import kotlinx.coroutines.delay
import kotlin.math.max
import kotlin.time.Duration.Companion.seconds

/**
 * [CommonSenseApi] through the Apify actor ([ApifyApi.ACTOR]): one run per lookup, whatever the
 * number of titles (each run costs $0.10 to start, then $0.0005 a review). Checking reads the
 * results as they come; the run can carry on after it has everything, so the caller stops it.
 */
@ContributesBinding(AppScope::class)
@SingleIn(AppScope::class)
@Inject
class ApifyCommonSenseApi(http: HttpClient) : CommonSenseApi {

    companion object {
        private const val TAG = "ApifyCommonSenseApi"

        /** Startup (about 40 s) and margin, plus about 7 s a title (seen: 10 titles in under 2 minutes). */
        private const val BASE_TIMEOUT_SECONDS = 300
        private const val SECONDS_PER_TITLE = 10
        private const val MAX_TIMEOUT_SECONDS = 4 * 60 * 60

        /** 1 GB: one start charge ($0.10) instead of the actor's default two. */
        private const val MEMORY_MEGABYTES = 1024

        /** The start ($0.10), and a little over $0.0005 a review, so a stuck run can't spend more. */
        private const val START_CHARGE_USD = 0.11
        private const val CHARGE_PER_TITLE_USD = 0.0006
    }

    private val apify = ApifyApi(token = BuildConfig.APIFY_TOKEN, http = http)

    override suspend fun start(titles: List<String>): CommonSenseLookup = run(CommonSenseInput.search(titles), count = titles.size, what = "titles")

    override suspend fun startPages(pages: List<String>): CommonSenseLookup = run(CommonSenseInput.pages(pages), count = pages.size, what = "pages")

    /** One run for [count] titles or pages; every page read is charged, even one that doesn't exist. */
    private suspend fun run(input: CommonSenseInput, count: Int, what: String): CommonSenseLookup {
        check(BuildConfig.APIFY_TOKEN.isNotBlank()) { "no Apify token in this build (local.properties apify.token)" }
        val run = apify.startRun(
            input = input,
            timeoutSeconds = minOf(MAX_TIMEOUT_SECONDS, BASE_TIMEOUT_SECONDS + SECONDS_PER_TITLE * count),
            memoryMegabytes = MEMORY_MEGABYTES,
            maxChargeUsd = START_CHARGE_USD + CHARGE_PER_TITLE_USD * count,
        )
        Log.i(TAG, "looking up $count $what (run ${run.id})")
        return CommonSenseLookup(id = run.id, resultsId = run.defaultDatasetId)
    }

    override suspend fun check(lookup: CommonSenseLookup): LookupProgress {
        // Status first: results read after it has ended are complete.
        val run = apify.run(lookup.id)
        val results = apify.results(lookup.resultsId)
        // The count only: the rows are what was asked about.
        if (results.skipped > 0) Log.w(TAG, "run ${lookup.id}: ${results.skipped} rows couldn't be read")
        val matches = results.items.mapNotNull { item -> item.toMatch() }
        val state = when {
            run.isRunning -> LookupState.Running
            run.succeeded -> LookupState.Finished
            else -> LookupState.EndedEarly
        }
        Log.i(TAG, "run ${lookup.id}: ${matches.size} found, ${run.status}")
        return LookupProgress(matches, state)
    }

    override suspend fun stop(lookup: CommonSenseLookup) {
        apify.abort(lookup.id)
    }

    /** Null for a page that isn't a review (a wrong URL comes back as "Oops!…" with nothing in it). */
    private fun CommonSenseItem.toMatch(): CommonSenseMatch? {
        val page = url ?: return null
        if (releaseYear == null && ageRecommendation == null && overallRating == null) return null
        return CommonSenseMatch(
            query = matchedQuery ?: title,
            review = CommonSenseReview(
                url = page,
                title = title,
                year = releaseYear,
                mediaType = mediaType,
                ageRecommendation = ageRecommendation,
                officialRating = officialRating,
                overallRating = overallRating,
                parentsSay = parentsSay,
                kidsSay = kidsSay,
                verdict = verdict,
                contentAreas = ContentArea.entries.mapNotNull { area -> contentDomains[area.key()]?.let { area to it } }.toMap(),
            ),
        )
    }

    /** The actor's name for each content area. */
    private fun ContentArea.key(): String = when (this) {
        ContentArea.PositiveMessages -> "positive_messages"
        ContentArea.PositiveRoleModels -> "positive_role_models"
        ContentArea.DiverseRepresentations -> "diverse_representations"
        ContentArea.Violence -> "violence"
        ContentArea.Sex -> "sex"
        ContentArea.Language -> "language"
        ContentArea.Consumerism -> "consumerism"
        ContentArea.DrinkingDrugsSmoking -> "drinking_drugs_smoking"
    }
}
