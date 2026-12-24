package gives.robert.lgtv.feature.player.impl

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class TapeDeckTest {
    private class FakeTape(override var positionMs: Long) : Tape {
        override var onPlayWhileScanning: (() -> Unit)? = null
        var speed = 1f
        var paused = false
        override fun fastForward(speed: Float) { this.speed = speed }
        override fun startRewind() { paused = true }
        override fun rewindTo(positionMs: Long) { this.positionMs = positionMs.coerceAtLeast(0) }
        override fun playNormally(paused: Boolean) {
            speed = 1f
            this.paused = paused
        }
    }

    @Test
    fun rewindStepsBackAndStopsPausedAtTheStart() = runTest {
        val tape = FakeTape(positionMs = 1_000)
        val deck = TapeDeck(tape, backgroundScope)
        deck.press(TapeDirection.REWIND)
        advanceTimeBy(301)
        assertEquals(550, tape.positionMs) // 300 ms at 1.5 times
        assertEquals(TapeScan(TapeDirection.REWIND, 1.5f), deck.scan.value)
        advanceTimeBy(1_000)
        assertEquals(0, tape.positionMs)
        assertEquals(null, deck.scan.value)
        assertTrue(tape.paused)
        assertEquals(null, tape.onPlayWhileScanning)
    }

    @Test
    fun playStopsTheTapeWhereItIs() = runTest {
        val tape = FakeTape(positionMs = 60_000)
        val deck = TapeDeck(tape, backgroundScope)
        deck.press(TapeDirection.REWIND)
        advanceTimeBy(301)
        tape.onPlayWhileScanning!!()
        val stopped = tape.positionMs
        advanceTimeBy(5_000)
        assertEquals(stopped, tape.positionMs)
        assertEquals(false, tape.paused)
        deck.press(TapeDirection.FAST_FORWARD)
        deck.press(TapeDirection.FAST_FORWARD)
        assertEquals(3f, tape.speed)
    }
}
