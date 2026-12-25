package gives.robert.lgtv.data.account.impl

import gives.robert.lgtv.storage.api.AccountKey
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TestTimeSource
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PinAttemptsTest {
    private val time = TestTimeSource()
    private val attempts = PinAttempts(time)
    private val rob = AccountKey("http://den", "u1")

    private fun wrong() = attempts.attempt(rob) { false }

    private fun right() = attempts.attempt(rob) { true }

    @Test
    fun theFifthWrongTryInARowLocksEvenTheRightPinOut() {
        repeat(4) { assertEquals(PinAttempt.Wrong, wrong()) }
        assertEquals(PinAttempt.Locked(30.seconds), wrong())
        time += 10.seconds
        assertEquals(PinAttempt.Locked(20.seconds), right())
        assertNull("another account isn't", attempts.lockedFor(AccountKey("http://den", "u2")))
        time += 20.seconds
        assertEquals(PinAttempt.Right, right())
    }

    @Test
    fun theWaitDoublesUpToAQuarterHour() {
        val waits = listOf(30.seconds, 1.minutes, 2.minutes, 4.minutes, 8.minutes, 15.minutes, 15.minutes)
        waits.forEach { wait ->
            repeat(4) { assertEquals(PinAttempt.Wrong, wrong()) }
            assertEquals(PinAttempt.Locked(wait), wrong())
            time += wait
        }
    }

    @Test
    fun aRightPinStartsOver() {
        repeat(4) { wrong() }
        right()
        repeat(4) { assertEquals(PinAttempt.Wrong, wrong()) }
    }
}
