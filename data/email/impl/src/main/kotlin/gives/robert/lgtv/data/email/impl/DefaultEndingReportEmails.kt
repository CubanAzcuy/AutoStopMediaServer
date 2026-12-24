package gives.robert.lgtv.data.email.impl

import android.util.Log
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.coroutines.AppCoroutineScope
import gives.robert.lgtv.coroutines.AppDispatchers
import gives.robert.lgtv.data.email.api.EndingReportEmails
import gives.robert.lgtv.storage.api.EndingReportStore
import gives.robert.lgtv.storage.api.StoredEndingReport
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.time.Clock
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * [EndingReportEmails] through Gmail, with the address and app password from local.properties
 * (to the owner's own address). Without them, nothing is sent: the reports stay saved on the TV.
 */
@SingleIn(AppScope::class)
@ContributesBinding(AppScope::class)
@Inject
class DefaultEndingReportEmails(
    private val store: EndingReportStore,
    /** Sending outlives the screen that asked, and the session. */
    @AppCoroutineScope private val appScope: CoroutineScope,
    private val dispatchers: AppDispatchers,
    private val clock: Clock = Clock.System,
) : EndingReportEmails {

    companion object {
        private const val TAG = "EndingReportEmails"
    }

    /** One at a time, so a report isn't sent twice. */
    private val sending = Mutex()
    private val gmail = GmailSender(BuildConfig.REPORTS_EMAIL, BuildConfig.REPORTS_GMAIL_APP_PASSWORD)

    override fun sendUnsent() {
        appScope.launch(dispatchers.io) { sending.withLock { sendAll() } }
    }

    private suspend fun sendAll() {
        if (!gmail.configured) return
        for (report in store.unsent()) {
            val sending = runCatching { gmail.send("Bad ending: ${report.title}", bodyOf(report)) }
            if (sending.isFailure) {
                Log.w(TAG, "couldn't email a report: ${sending.exceptionOrNull()?.message}")
                return
            }
            store.markSent(report.id, clock.now().toEpochMilliseconds())
        }
    }

    private fun bodyOf(report: StoredEndingReport): String {
        val reachedAt = report.positionMs.milliseconds.hoursMinutesSeconds()
        val length = report.runtimeMs?.milliseconds?.hoursMinutesSeconds() ?: "unknown"
        val whenReported = SimpleDateFormat("EEE d MMM yyyy, HH:mm", Locale.getDefault()).format(Date(report.reportedAtMillis))
        return listOf(
            "${report.title} ends wrong.",
            "",
            "Reported by: ${report.accountName}",
            "When: $whenReported",
            "Where it was: $reachedAt of $length",
            "Open it: ${report.baseUrl.trimEnd('/')}/web/#/details?id=${report.itemId}",
            "Item id: ${report.itemId}",
        ).joinToString("\n")
    }

    /** "1:02:03". */
    private fun Duration.hoursMinutesSeconds(): String =
        toComponents { hours, minutes, seconds, _ -> "%d:%02d:%02d".format(hours, minutes, seconds) }
}
