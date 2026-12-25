package gives.robert.lgtv.data.library.impl.reports

import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.coroutines.launchToFinish
import gives.robert.lgtv.data.library.api.EndingReports
import gives.robert.lgtv.sdk.api.contentOrNull
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionCoroutineScope
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.storage.api.EndingReportStore
import gives.robert.lgtv.storage.api.StoredEndingReport
import kotlin.time.Clock
import kotlinx.coroutines.CoroutineScope

/** [EndingReports] for the signed-in account: saved in [store] (EndingReportEmails sends them). */
@ContributesBinding(SessionScope::class)
@Inject
class DefaultEndingReports(
    private val active: AccountSession,
    private val library: LibraryRepository,
    private val store: EndingReportStore,
    /** The session's scope: a save outlives the screen that asked. */
    @SessionCoroutineScope private val sessionScope: CoroutineScope,
    private val clock: Clock = Clock.System,
) : EndingReports {

    override fun report(item: MediaItem, positionMs: Long, onSaved: () -> Unit) {
        sessionScope.launchToFinish {
            save(item, positionMs)
            onSaved()
        }
    }

    private suspend fun save(item: MediaItem, positionMs: Long) {
        store.save(
            StoredEndingReport(
                baseUrl = active.baseUrl,
                accountId = active.accountId,
                accountName = active.displayName,
                itemId = item.id,
                title = titleOf(item),
                filePath = null,
                positionMs = positionMs,
                runtimeMs = item.runtime?.inWholeMilliseconds,
                reportedAtMillis = clock.now().toEpochMilliseconds(),
            ),
        )
    }

    /** A movie's name; an episode's "Show · S1 · E3 · Its name". */
    private suspend fun titleOf(item: MediaItem): String {
        if (item.type != ItemType.EPISODE) return item.name
        val show = item.seriesId?.let { showId -> library.details(showId).contentOrNull()?.name }
        val number = listOfNotNull(item.seasonNumber?.let { season -> "S$season" }, item.episodeNumber?.let { episode -> "E$episode" })
        return (listOfNotNull(show) + number + item.name).joinToString(" · ")
    }
}
