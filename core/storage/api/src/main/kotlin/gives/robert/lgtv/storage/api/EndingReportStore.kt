package gives.robert.lgtv.storage.api

/** A "bad ending" report as saved: who, which title, where it was ([positionMs]) and its length. */
data class StoredEndingReport(
    val id: Long = 0,
    val baseUrl: String,
    val accountId: String,
    val accountName: String,
    val itemId: String,
    val title: String,
    val filePath: String?,
    val positionMs: Long,
    val runtimeMs: Long?,
    val reportedAtMillis: Long,
)

/** "Bad ending" reports, as rows: saved, read back until sent, marked sent. */
interface EndingReportStore {
    suspend fun save(report: StoredEndingReport)

    /** The reports not sent yet, oldest first. */
    suspend fun unsent(): List<StoredEndingReport>

    suspend fun markSent(id: Long, atMillis: Long)
}
