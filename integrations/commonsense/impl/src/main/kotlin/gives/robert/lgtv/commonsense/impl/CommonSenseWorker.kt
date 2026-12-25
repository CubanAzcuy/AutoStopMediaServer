package gives.robert.lgtv.commonsense.impl

import android.content.Context
import android.util.Log
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.Data
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequest
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import gives.robert.lgtv.ai.api.LanguageModel
import gives.robert.lgtv.commonsense.api.CommonSenseApi
import gives.robert.lgtv.commonsense.api.CommonSenseLookup
import gives.robert.lgtv.commonsense.api.CommonSenseMatch
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.commonsense.api.LookupProgress
import gives.robert.lgtv.commonsense.api.LookupState
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.CatalogStore
import gives.robert.lgtv.storage.api.LibraryOwner
import java.util.concurrent.TimeUnit
import kotlin.coroutines.cancellation.CancellationException
import kotlin.time.Duration.Companion.minutes
import kotlin.time.TimeSource

/**
 * The Common Sense sync, in the background (WorkManager: it carries on with the app closed, and
 * waits for a network). Each worker is quick; the lookups run on Apify. In phases:
 *
 * 1. **Titles:** one search for every title never looked up; a check every
 *    [CHECK_EVERY_MINUTES] saves the reviews found so far (they show at once).
 * 2. **Pages** (the backup): for the titles the search missed, candidate review pages (the
 *    language model's suggestions and guesses from the title, see [CandidatePages]) are gathered
 *    (a batch of titles per worker, each saved as it's found, so no worker runs long), then read in
 *    one run; a page is kept when its year and kind fit the title. What's still missing then is
 *    marked not found (never asked about again; it can be linked by hand).
 * 3. **Page** (by hand, its own work): one page the user chose for one title, taken as it is.
 *
 * A lookup that has finished gets one more check a minute later before anything is marked (the
 * results list lags the run's status). One that ends early marks nothing: the next sync retries.
 */
internal class CommonSenseWorker(
    context: Context,
    parameters: WorkerParameters,
    private val catalog: CatalogStore,
    private val commonSense: CommonSenseApi,
    private val model: LanguageModel,
) : CoroutineWorker(context, parameters) {

    companion object {
        private const val TAG = "CommonSenseWorker"
        private const val CHECK_EVERY_MINUTES = 1L

        /** A start or check that fails (no network, Apify down) is tried this many times. */
        private const val MAX_ATTEMPTS = 5

        /** The backup asks about at most this many titles per sync (a question each). */
        private const val MAX_BACKUP_TITLES = 80

        /** How many of them one worker asks about, and the longest it goes on asking: WorkManager stops one at 10 minutes. */
        private const val BACKUP_BATCH = 15
        private val BATCH_TIME = 6.minutes

        /** Where the runs just started are saved (see [StartedRuns]). */
        private const val RUNS_FILE = "common_sense_runs"

        const val BASE_URL = "baseUrl"
        const val USER_ID = "userId"
        private const val PHASE = "phase"
        private const val LOOKUP_ID = "lookupId"
        private const val RESULTS_ID = "resultsId"
        private const val ASKED = "asked"
        private const val SAW_FINISHED = "sawFinished"
        private const val ITEM_ID = "itemId"
        private const val PAGE_URL = "pageUrl"
        const val RATED = "rated"
        const val TOTAL = "total"
        const val REASON = "reason"

        private const val TITLES = "titles"
        private const val CANDIDATES = "candidates"
        private const val PAGES = "pages"
        private const val PAGE = "page"

        /** One sync at a time per user on a server. */
        fun uniqueName(owner: LibraryOwner): String = "common-sense-sync:${owner.baseUrl}:${owner.userId}"

        /** One page by hand at a time per title. */
        fun pageWorkName(owner: LibraryOwner, itemId: String): String = "common-sense-page:${owner.baseUrl}:$itemId"

        /** Starts a sync for [owner]. */
        fun startRequest(owner: LibraryOwner): OneTimeWorkRequest =
            request(workDataOf(BASE_URL to owner.baseUrl, USER_ID to owner.userId, PHASE to TITLES), delayed = false)

        /** Links [itemId] to the review at [pageUrl], by hand. */
        fun pageRequest(owner: LibraryOwner, itemId: String, pageUrl: String): OneTimeWorkRequest =
            request(workDataOf(BASE_URL to owner.baseUrl, USER_ID to owner.userId, PHASE to PAGE, ITEM_ID to itemId, PAGE_URL to pageUrl), delayed = false)

        private fun request(input: Data, delayed: Boolean): OneTimeWorkRequest =
            OneTimeWorkRequestBuilder<CommonSenseWorker>()
                .setInputData(input)
                .apply { if (delayed) setInitialDelay(CHECK_EVERY_MINUTES, TimeUnit.MINUTES) }
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 1, TimeUnit.MINUTES)
                .build()
    }

    private val owner: LibraryOwner? by lazy {
        val baseUrl = inputData.getString(BASE_URL)
        val userId = inputData.getString(USER_ID)
        if (baseUrl == null || userId == null) null else LibraryOwner(baseUrl, userId)
    }

    /** The lookup this worker checks; null for a worker that starts one. */
    private val lookup: CommonSenseLookup? by lazy {
        val id = inputData.getString(LOOKUP_ID)
        val results = inputData.getString(RESULTS_ID)
        if (id == null || results == null) null else CommonSenseLookup(id, results)
    }

    private val runs: StartedRuns by lazy { StartedRuns(applicationContext.getSharedPreferences(RUNS_FILE, Context.MODE_PRIVATE)) }

    override suspend fun doWork(): Result {
        val owner = owner ?: return Result.failure()
        return try {
            // Being checked: the run is in this worker's input from here on.
            if (lookup != null) runs.forget(runKey(owner))
            when (inputData.getString(PHASE)) {
                PAGE -> page(owner)
                CANDIDATES -> findCandidates(owner)
                PAGES -> checkPages(owner, lookup ?: return Result.failure())
                else -> lookup?.let { started -> checkTitles(owner, started) } ?: startTitles(owner)
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            Log.w(TAG, "attempt ${runAttemptCount + 1} failed", failure)
            if (runAttemptCount + 1 < MAX_ATTEMPTS) Result.retry()
            else {
                runs.forget(runKey(owner))
                Result.failure(workDataOf(REASON to (failure.message ?: failure.javaClass.simpleName)))
            }
        }
    }

    /** The place in [runs] of this work's run (or, with another [phase], of the run it starts for that). */
    private fun runKey(owner: LibraryOwner, phase: String = inputData.getString(PHASE) ?: TITLES): String {
        val itemId = inputData.getString(ITEM_ID)
        return if (phase == PAGE && itemId != null) pageWorkName(owner, itemId) else "${uniqueName(owner)}:$phase"
    }

    // ── 1. Titles ──────────────────────────────────────────────────────────────────────────────────

    private suspend fun startTitles(owner: LibraryOwner): Result {
        val toLookUp = catalog.notLookedUp(owner)
        if (toLookUp.isEmpty()) return Result.success(progress(rated = 0, total = 0))
        val titles = toLookUp.map { item -> item.title }.distinct()
        val started = runs.startOnce(runKey(owner), titles) { commonSense.start(titles) }
        queueCheck(owner, TITLES, started, asked = titles.size, rated = 0, total = toLookUp.size)
        return Result.success(progress(rated = 0, total = toLookUp.size))
    }

    private suspend fun checkTitles(owner: LibraryOwner, lookup: CommonSenseLookup): Result {
        val progress = commonSense.check(lookup)
        // Titles already linked drop out of this list, so each check only saves new finds.
        val waiting = catalog.notLookedUp(owner)
        val found = waiting.matched { item -> progress.matches.firstOrNull { match -> match.isFor(item) } }
        catalog.saveCommonSense(owner.baseUrl, found, notFound = emptyList())
        val rated = inputData.getInt(RATED, 0) + found.size
        return whenSettled(owner, TITLES, lookup, progress, rated) {
            // Settled: what the search missed goes to the backup, which starts from nothing saved.
            catalog.clearCandidates(owner.baseUrl)
            if (waiting.any { item -> item.itemId !in found }) queueCandidates(owner, rated, inputData.getInt(TOTAL, 0))
            Result.success(progress(rated, inputData.getInt(TOTAL, 0)))
        }
    }

    // ── 2. Pages: the backup ───────────────────────────────────────────────────────────────────────

    /**
     * Gathers candidate pages for the next batch of missed titles, saving after each one; queues
     * itself again while titles are left, then starts the run that reads them all.
     */
    private suspend fun findCandidates(owner: LibraryOwner): Result {
        val rated = inputData.getInt(RATED, 0)
        val total = inputData.getInt(TOTAL, 0)
        // Beyond the cap: not tried this time; left unmarked, so the next sync tries them.
        val trying = catalog.notLookedUp(owner).take(MAX_BACKUP_TITLES)
        val candidates = catalog.candidates(owner.baseUrl).toMutableMap()
        val pages = CandidatePages(model)
        val batchStarted = TimeSource.Monotonic.markNow()
        for (item in trying.filter { item -> item.itemId !in candidates }.take(BACKUP_BATCH)) {
            // Stopped by WorkManager: run again, carrying on from what's saved.
            if (isStopped) return Result.retry()
            if (batchStarted.elapsedNow() > BATCH_TIME) break
            candidates[item.itemId] = pages.forItem(item)
            catalog.saveCandidates(owner.baseUrl, candidates.toMap())
        }
        if (trying.any { item -> item.itemId !in candidates }) {
            queueCandidates(owner, rated, total)
            return Result.success(progress(rated, total))
        }
        val tryingIds = trying.map { item -> item.itemId }.toSet()
        val wanted = candidates.filterKeys { itemId -> itemId in tryingIds }
        if (wanted.isEmpty()) return Result.success(progress(rated, total))
        catalog.saveCandidates(owner.baseUrl, wanted)
        val urls = wanted.values.flatten().distinct()
        Log.i(TAG, "backup: ${urls.size} candidate pages for ${wanted.size} titles")
        // Under the name the check of these pages forgets.
        val started = runs.startOnce(runKey(owner, PAGES), urls) { commonSense.startPages(urls) }
        queueCheck(owner, PAGES, started, asked = urls.size, rated = rated, total = total)
        return Result.success(progress(rated, total))
    }

    private fun queueCandidates(owner: LibraryOwner, rated: Int, total: Int) {
        val input = workDataOf(BASE_URL to owner.baseUrl, USER_ID to owner.userId, PHASE to CANDIDATES, RATED to rated, TOTAL to total)
        WorkManager.getInstance(applicationContext).enqueueUniqueWork(uniqueName(owner), ExistingWorkPolicy.APPEND_OR_REPLACE, request(input, delayed = false))
    }

    private suspend fun checkPages(owner: LibraryOwner, lookup: CommonSenseLookup): Result {
        val progress = commonSense.check(lookup)
        val candidates = catalog.candidates(owner.baseUrl)
        val waiting = catalog.notLookedUp(owner).filter { item -> item.itemId in candidates }
        val byPage = progress.matches.associateBy { match -> match.review.url.trimEnd('/') }
        // An item's candidates in order; the first page that's read and fits it.
        val found = waiting.matched { item ->
            candidates[item.itemId].orEmpty().firstNotNullOfOrNull { page -> byPage[page.trimEnd('/')]?.takeIf { match -> match.review.fits(item) } }
        }
        catalog.saveCommonSense(owner.baseUrl, found, notFound = emptyList())
        val rated = inputData.getInt(RATED, 0) + found.size
        return whenSettled(owner, PAGES, lookup, progress, rated) {
            catalog.saveCommonSense(owner.baseUrl, found = emptyMap(), notFound = waiting.map { item -> item.itemId } - found.keys)
            catalog.clearCandidates(owner.baseUrl)
            Result.success(progress(rated, inputData.getInt(TOTAL, 0)))
        }
    }

    // ── 3. A page by hand ──────────────────────────────────────────────────────────────────────────

    /** Starts reading the user's page, then checks it until it's in; links it whatever its year. */
    private suspend fun page(owner: LibraryOwner): Result {
        val itemId = inputData.getString(ITEM_ID) ?: return Result.failure()
        val pageUrl = inputData.getString(PAGE_URL) ?: return Result.failure()
        val reading = lookup ?: runs.startOnce(runKey(owner), listOf(pageUrl)) { commonSense.startPages(listOf(pageUrl)) }
            .also { started -> queuePageCheck(owner, started, itemId, pageUrl) }
        if (lookup == null) return Result.success()
        val progress = commonSense.check(reading)
        val review = progress.matches.firstOrNull()?.review
        if (review != null) {
            catalog.saveCommonSense(owner.baseUrl, mapOf(itemId to review), notFound = emptyList())
            if (progress.state == LookupState.Running) runCatching { commonSense.stop(reading) }
            return Result.success()
        }
        return when {
            progress.state == LookupState.Running || !inputData.getBoolean(SAW_FINISHED, false) -> {
                queuePageCheck(owner, reading, itemId, pageUrl, sawFinished = progress.state != LookupState.Running)
                Result.success()
            }
            else -> Result.failure(workDataOf(REASON to "that address isn't a Common Sense review page"))
        }
    }

    // ── Shared ─────────────────────────────────────────────────────────────────────────────────────

    /** Each item paired with its review, for those [findFor] finds one for. */
    private inline fun List<CatalogItem>.matched(findFor: (CatalogItem) -> CommonSenseMatch?): Map<String, CommonSenseReview> =
        mapNotNull { item -> findFor(item)?.let { match -> item.itemId to match.review } }.toMap()

    /**
     * After a check: queues the next while the lookup runs; once it has finished (or has
     * everything), stops it and queues one more check a minute on; on that one, [onSettled].
     */
    private suspend fun whenSettled(
        owner: LibraryOwner,
        phase: String,
        lookup: CommonSenseLookup,
        progress: LookupProgress,
        rated: Int,
        onSettled: suspend () -> Result,
    ): Result {
        val asked = inputData.getInt(ASKED, 0)
        val total = inputData.getInt(TOTAL, 0)
        val allIn = progress.matches.size >= asked
        val finished = progress.state == LookupState.Finished || allIn
        return when {
            progress.state == LookupState.Running && !allIn -> {
                queueCheck(owner, phase, lookup, asked, rated, total)
                Result.success(progress(rated, total))
            }
            finished && !inputData.getBoolean(SAW_FINISHED, false) -> {
                if (progress.state == LookupState.Running) runCatching { commonSense.stop(lookup) }
                queueCheck(owner, phase, lookup, asked, rated, total, sawFinished = true)
                Result.success(progress(rated, total))
            }
            finished -> onSettled()
            else -> Result.failure(workDataOf(RATED to rated, TOTAL to total, REASON to "the lookup ended early; sync again for the rest"))
        }
    }

    private fun queueCheck(owner: LibraryOwner, phase: String, lookup: CommonSenseLookup, asked: Int, rated: Int, total: Int, sawFinished: Boolean = false) {
        val input = workDataOf(
            BASE_URL to owner.baseUrl, USER_ID to owner.userId, PHASE to phase, LOOKUP_ID to lookup.id, RESULTS_ID to lookup.resultsId,
            ASKED to asked, RATED to rated, TOTAL to total, SAW_FINISHED to sawFinished,
        )
        WorkManager.getInstance(applicationContext).enqueueUniqueWork(uniqueName(owner), ExistingWorkPolicy.APPEND_OR_REPLACE, request(input, delayed = true))
    }

    private fun queuePageCheck(owner: LibraryOwner, lookup: CommonSenseLookup, itemId: String, pageUrl: String, sawFinished: Boolean = false) {
        val input = workDataOf(
            BASE_URL to owner.baseUrl, USER_ID to owner.userId, PHASE to PAGE, ITEM_ID to itemId, PAGE_URL to pageUrl,
            LOOKUP_ID to lookup.id, RESULTS_ID to lookup.resultsId, SAW_FINISHED to sawFinished,
        )
        WorkManager.getInstance(applicationContext)
            .enqueueUniqueWork(pageWorkName(owner, itemId), ExistingWorkPolicy.APPEND_OR_REPLACE, request(input, delayed = true))
    }

    private fun progress(rated: Int, total: Int): Data = workDataOf(RATED to rated, TOTAL to total)
}
