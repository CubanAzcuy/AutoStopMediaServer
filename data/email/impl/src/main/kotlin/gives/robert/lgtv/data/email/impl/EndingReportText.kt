package gives.robert.lgtv.data.email.impl

import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.storage.api.StoredEndingReport
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds

/** The email for [report], from a server of [kind] (null: the server's gone), reported at [whenReported]. */
internal fun endingReportBody(report: StoredEndingReport, kind: ServerKind?, whenReported: String): String {
    val reachedAt = report.positionMs.milliseconds.hoursMinutesSeconds()
    val length = report.runtimeMs?.milliseconds?.hoursMinutesSeconds() ?: "unknown"
    return listOfNotNull(
        "${report.title} ends wrong.",
        "",
        "Reported by: ${report.accountName}",
        "When: $whenReported",
        "Where it was: $reachedAt of $length",
        webLinkOf(kind, report.baseUrl, report.itemId)?.let { link -> "Open it: $link" },
        "Item id: ${report.itemId}",
    ).joinToString("\n")
}

/**
 * The title's page in the server's web app; null when there's no right link to give. Plex's needs
 * the server's machine id, which isn't saved, so Plex gets none.
 */
internal fun webLinkOf(kind: ServerKind?, baseUrl: String, itemId: String): String? = when (kind) {
    ServerKind.JELLYFIN -> "${baseUrl.trimEnd('/')}/web/#/details?id=$itemId"
    ServerKind.PLEX, null -> null
}

/** "1:02:03". */
private fun Duration.hoursMinutesSeconds(): String =
    toComponents { hours, minutes, seconds, _ -> "%d:%02d:%02d".format(hours, minutes, seconds) }
