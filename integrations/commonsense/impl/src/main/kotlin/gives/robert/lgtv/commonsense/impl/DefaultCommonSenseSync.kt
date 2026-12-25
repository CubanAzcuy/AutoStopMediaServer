package gives.robert.lgtv.commonsense.impl

import android.app.Application
import android.util.Log
import androidx.work.ExistingWorkPolicy
import androidx.work.WorkInfo
import androidx.work.WorkManager
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.commonsense.api.CommonSenseMatch
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.commonsense.api.CommonSenseSync
import gives.robert.lgtv.commonsense.api.PageLookup
import gives.robert.lgtv.commonsense.api.SyncProgress
import gives.robert.lgtv.commonsense.api.normalizedReviewUrl
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SessionCoroutineScope
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.CatalogKind
import gives.robert.lgtv.storage.api.LibraryOwner
import kotlin.math.abs
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/**
 * [CommonSenseSync] for the signed-in user. Starting it loads their movies and shows (the
 * LibraryRepository saves the owner's lists), then hands the slow part, the Common Sense lookups, to
 * WorkManager ([CommonSenseWorker]): it carries on in the background, ratings appear as each
 * batch is saved, and [progress] follows the work, even after the app restarts.
 *
 * Only the owner changes ratings (a sub account shares the owner's server user, so anything it
 * saved would count for everyone): for a sub account, [start] and [linkPage] do nothing.
 */
@ContributesBinding(SessionScope::class)
@SingleIn(SessionScope::class)
@Inject
class DefaultCommonSenseSync(
    private val library: LibraryRepository,
    /** Who's signed in, where. */
    private val active: AccountSession,
    application: Application,
    /** The session's: following the work stops with it (the work itself is WorkManager's and carries on). */
    @SessionCoroutineScope private val scope: CoroutineScope,
) : CommonSenseSync {

    companion object {
        private const val TAG = "CommonSenseSync"
    }

    private val workManager = WorkManager.getInstance(application)
    private val owner: LibraryOwner? = active.user?.let { user -> LibraryOwner(active.baseUrl, user.id) }

    /** Loading the lists before the work is queued (quick, but not instant). */
    private val loadingLists = MutableStateFlow(false)

    /** Why the last [start] couldn't load the lists (nothing was queued then); null if it could. */
    private val loadFailure = MutableStateFlow<String?>(null)

    override val progress: StateFlow<SyncProgress> =
        if (owner == null) MutableStateFlow(SyncProgress.Failed("not signed in as a user"))
        else combine(workManager.getWorkInfosForUniqueWorkFlow(CommonSenseWorker.uniqueName(owner)), loadingLists, loadFailure) { work, loading, failure ->
            when {
                loading -> SyncProgress.Running(rated = 0, total = 0)
                failure != null -> SyncProgress.Failed(failure)
                else -> progressOf(work)
            }
        }.stateIn(scope, SharingStarted.Eagerly, SyncProgress.Idle)

    override fun start() {
        val syncFor = owner ?: return
        if (active !is PrimaryAccountOwner || progress.value is SyncProgress.Running) return
        scope.launch {
            loadFailure.value = null
            loadingLists.value = true
            try {
                val failure = listOf(LibraryType.MOVIES, LibraryType.SHOWS)
                    .firstNotNullOfOrNull { type -> (library.fetchAll(type) as? ApiResult.Error)?.type?.message }
                if (failure != null) {
                    loadFailure.value = "couldn't load your library: $failure"
                    return@launch
                }
            } finally {
                loadingLists.value = false
            }
            Log.i(TAG, "queuing the Common Sense sync")
            workManager.enqueueUniqueWork(CommonSenseWorker.uniqueName(syncFor), ExistingWorkPolicy.KEEP, CommonSenseWorker.startRequest(syncFor))
        }
    }

    override fun linkPage(itemId: String, pageUrl: String) {
        val linkFor = owner ?: return
        if (active !is PrimaryAccountOwner) return
        val page = normalizedReviewUrl(pageUrl) ?: return
        Log.i(TAG, "reading a page linked by hand")
        workManager.enqueueUniqueWork(
            CommonSenseWorker.pageWorkName(linkFor, itemId),
            ExistingWorkPolicy.REPLACE,
            CommonSenseWorker.pageRequest(linkFor, itemId, page),
        )
    }

    override fun pageLookup(itemId: String): Flow<PageLookup> {
        val linkFor = owner ?: return flowOf(PageLookup.None)
        return workManager.getWorkInfosForUniqueWorkFlow(CommonSenseWorker.pageWorkName(linkFor, itemId))
            .map { work -> pageLookupOf(work.map { info -> info.state to info.outputData.getString(CommonSenseWorker.REASON) }) }
            .distinctUntilChanged()
    }

    /** The sync's state from its workers: one running or waiting, else how the last one ended. */
    private fun progressOf(work: List<WorkInfo>): SyncProgress {
        if (work.isEmpty()) return SyncProgress.Idle
        // The newest finished worker carries the counts along.
        val latest = work.filter { info -> info.state.isFinished }.maxByOrNull { info -> info.outputData.getInt(CommonSenseWorker.RATED, 0) }?.outputData
        val rated = latest?.getInt(CommonSenseWorker.RATED, 0) ?: 0
        val total = latest?.getInt(CommonSenseWorker.TOTAL, 0) ?: 0
        if (work.any { info -> !info.state.isFinished }) return SyncProgress.Running(rated = rated, total = total)
        work.firstOrNull { info -> info.state == WorkInfo.State.FAILED }?.let { failed ->
            return SyncProgress.Failed(failed.outputData.getString(CommonSenseWorker.REASON) ?: "the lookup failed")
        }
        return SyncProgress.Done(rated = rated, total = total)
    }
}

/** A movie's year may differ by this much: Common Sense gives the US release (anime, foreign films). */
private const val MOVIE_YEAR_SLACK = 2

/** Whether this review, found by searching for [CommonSenseMatch.query], is [item]'s: the same title, and [fits]. */
internal fun CommonSenseMatch.isFor(item: CatalogItem): Boolean =
    query.equals(item.title, ignoreCase = true) && review.fits(item)

/**
 * Whether the review's year and kind fit [item] (any title: a page found for it may use another,
 * like its US title):
 * - a show: any year (Common Sense dates a show by its US run: Dragon Ball 1986 is its 1995).
 * - a movie: a movie review within [MOVIE_YEAR_SLACK] years (further apart is usually another
 *   film of the same name: Ghost in the Shell 1995 vs 2017), or a TV review of the same year (a
 *   TV movie: Mr. Monk's Last Case).
 */
internal fun CommonSenseReview.fits(item: CatalogItem): Boolean {
    val reviewYear = year
    val itemYear = item.year
    val yearGap = if (reviewYear == null || itemYear == null) 0 else abs(reviewYear - itemYear)
    return when (item.kind) {
        CatalogKind.SHOW -> mediaType != "movie"
        CatalogKind.MOVIE -> when (mediaType) {
            "tv" -> yearGap == 0
            else -> yearGap <= MOVIE_YEAR_SLACK
        }
    }
}
