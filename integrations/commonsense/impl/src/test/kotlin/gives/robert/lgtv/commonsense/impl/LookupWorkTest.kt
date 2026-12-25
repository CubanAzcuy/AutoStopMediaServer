package gives.robert.lgtv.commonsense.impl

import androidx.work.WorkInfo
import gives.robert.lgtv.commonsense.api.CommonSenseLookup
import gives.robert.lgtv.commonsense.api.PageLookup
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LookupWorkTest {

    @Test
    fun aPageLookupFollowsItsWorkers() {
        assertEquals(PageLookup.None, pageLookupOf(emptyList()))
        assertEquals(PageLookup.Reading, pageLookupOf(listOf(WorkInfo.State.SUCCEEDED to null, WorkInfo.State.ENQUEUED to null)))
        assertEquals(PageLookup.Read, pageLookupOf(listOf(WorkInfo.State.SUCCEEDED to null)))
        assertEquals(
            PageLookup.Failed("no page"),
            pageLookupOf(listOf(WorkInfo.State.SUCCEEDED to null, WorkInfo.State.FAILED to "no page")),
        )
        assertEquals(PageLookup.None, pageLookupOf(listOf(WorkInfo.State.CANCELLED to null)))
    }

    @Test
    fun aSavedRunIsReusedOnlyForTheSameTitles() {
        val record = runRecord(CommonSenseLookup("run-1", "data-1"), listOf("Heat", "Arrival"))
        assertEquals(CommonSenseLookup("run-1", "data-1"), savedRun(record, listOf("Arrival", "Heat")))
        assertNull(savedRun(record, listOf("Heat")))
        assertNull(savedRun(null, listOf("Heat")))
        assertNull(savedRun("broken", listOf("Heat")))
    }
}
