package gives.robert.lgtv.storage.impl

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.storage.api.EndingReportStore
import gives.robert.lgtv.storage.api.StoredEndingReport
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** [EndingReportStore] on the app's SQLite database (EndingReport.sq). */
@ContributesBinding(AppScope::class)
@Inject
class SqlEndingReportStore(
    private val database: LookingGlassDatabase,
    private val io: CoroutineDispatcher = Dispatchers.IO,
) : EndingReportStore {

    private val reports get() = database.endingReportQueries

    override suspend fun save(report: StoredEndingReport) = withContext(io) {
        reports.insertReport(
            report.baseUrl, report.accountId, report.accountName, report.itemId, report.title,
            report.filePath, report.positionMs, report.runtimeMs, report.reportedAtMillis,
        )
        Unit
    }

    override suspend fun unsent(): List<StoredEndingReport> = withContext(io) {
        reports.unsent().executeAsList().map { row ->
            StoredEndingReport(
                id = row.id,
                baseUrl = row.base_url,
                accountId = row.account_id,
                accountName = row.account_name,
                itemId = row.item_id,
                title = row.title,
                filePath = row.file_path,
                positionMs = row.position_ms,
                runtimeMs = row.runtime_ms,
                reportedAtMillis = row.reported_at,
            )
        }
    }

    override suspend fun markSent(id: Long, atMillis: Long) = withContext(io) {
        reports.markSent(atMillis, id)
        Unit
    }
}
