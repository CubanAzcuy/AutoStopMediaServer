package gives.robert.lgtv.testing

import gives.robert.lgtv.storage.api.EndingReportStore
import gives.robert.lgtv.storage.api.StoredEndingReport

/** [EndingReportStore] in memory: [saved] holds every report, [sent] the ids marked sent. */
class FakeEndingReportStore : EndingReportStore {
    val saved = mutableListOf<StoredEndingReport>()
    val sent = mutableSetOf<Long>()

    override suspend fun save(report: StoredEndingReport) {
        saved += report.copy(id = saved.size + 1L)
    }

    override suspend fun unsent(): List<StoredEndingReport> = saved.filter { it.id !in sent }

    override suspend fun markSent(id: Long, atMillis: Long) {
        sent += id
    }
}
