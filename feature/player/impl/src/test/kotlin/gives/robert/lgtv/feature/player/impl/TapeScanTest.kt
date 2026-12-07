package gives.robert.lgtv.feature.player.impl

import org.junit.Assert.assertEquals
import org.junit.Test

class TapeScanTest {

    @Test
    fun eachPressStepsUpThenBackToPlaying() {
        val fastForward = TapeDirection.FAST_FORWARD
        val first = TapeScan.after(null, fastForward)
        val second = TapeScan.after(first, fastForward)
        val third = TapeScan.after(second, fastForward)
        assertEquals(listOf(1.5f, 3f, 6f), listOfNotNull(first, second, third).map { it.speed })
        assertEquals(null, TapeScan.after(third, fastForward))
    }

    @Test
    fun theOtherButtonStartsThatWayAtTheFirstSpeed() {
        val rewinding = TapeScan.after(TapeScan(TapeDirection.FAST_FORWARD, 6f), TapeDirection.REWIND)
        assertEquals(TapeScan(TapeDirection.REWIND, 1.5f), rewinding)
        assertEquals("◀◀ 1.5×", rewinding?.label)
        assertEquals("▶▶ 3×", TapeScan(TapeDirection.FAST_FORWARD, 3f).label)
    }
}
