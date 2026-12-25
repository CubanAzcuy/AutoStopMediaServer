package gives.robert.lgtv.data.email.impl

import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.storage.api.StoredEndingReport
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class EndingReportTextTest {
    private val report = StoredEndingReport(
        baseUrl = "http://den/",
        accountId = "u1",
        accountName = "Sam",
        itemId = "abc",
        title = "The Blue Kettle",
        filePath = null,
        positionMs = 3_723_000,
        runtimeMs = null,
        reportedAtMillis = 0,
    )

    @Test
    fun aJellyfinReportLinksToTheTitle() {
        assertEquals(
            listOf(
                "The Blue Kettle ends wrong.",
                "",
                "Reported by: Sam",
                "When: today",
                "Where it was: 1:02:03 of unknown",
                "Open it: http://den/web/#/details?id=abc",
                "Item id: abc",
            ).joinToString("\n"),
            endingReportBody(report, ServerKind.JELLYFIN, "today"),
        )
    }

    @Test
    fun plexAndAForgottenServerGetNoLink() {
        assertFalse(endingReportBody(report, ServerKind.PLEX, "today").contains("Open it"))
        assertFalse(endingReportBody(report, null, "today").contains("Open it"))
    }
}
