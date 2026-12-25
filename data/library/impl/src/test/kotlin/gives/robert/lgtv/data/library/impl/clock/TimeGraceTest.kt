package gives.robert.lgtv.data.library.impl.clock

import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.data.library.api.TimeGrace
import gives.robert.lgtv.data.library.api.WatchSession
import org.junit.Test
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import kotlin.time.Duration
import kotlin.time.Duration.Companion.hours
import kotlin.time.Duration.Companion.minutes

class TimeGraceTest {

    @Test
    fun `the grace at each point`() {
        val expected = mapOf(10 to 2, 15 to 3, 30 to 5, 60 to 7, 90 to 9, 105 to 11, 120 to 13, 180 to 15, 360 to 28)
        expected.forEach { (left, grace) -> assertEquals("at $left min", grace.minutes, TimeGrace.of(left.minutes)) }
    }

    @Test
    fun `between points it's in between`() {
        assertEquals(6.minutes, TimeGrace.of(45.minutes))
        assertEquals(Duration.ZERO, TimeGrace.of(Duration.ZERO))
        assertEquals(1.minutes, TimeGrace.of(5.minutes))
    }

    @Test
    fun `rewinding is only off for a timed account low on time`() {
        assertTrue(TimeGrace.canRewind(WatchSession.Unlimited))
        assertTrue(TimeGrace.canRewind(WatchSession.Active(minutesLeft = 6)))
        assertFalse(TimeGrace.canRewind(WatchSession.Active(minutesLeft = 5)))
        assertFalse(TimeGrace.canRewind(WatchSession.Active(minutesLeft = 0)))
        assertFalse(TimeGrace.canRewind(WatchSession.Ended(EndReason.NO_TIME_LEFT)))
    }

    @Test
    fun `a film a little over the time left fits`() {
        assertTrue(TimeGrace.fits(1.hours + 39.minutes, 1.hours + 30.minutes))
        assertFalse(TimeGrace.fits(1.hours + 40.minutes, 1.hours + 30.minutes))
    }
}
