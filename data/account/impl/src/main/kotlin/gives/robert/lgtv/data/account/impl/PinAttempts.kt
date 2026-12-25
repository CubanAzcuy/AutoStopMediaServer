package gives.robert.lgtv.data.account.impl

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.storage.api.AccountKey
import kotlin.time.ComparableTimeMark
import kotlin.time.Duration
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TimeSource

/** How a try at a PIN went. */
sealed interface PinAttempt {
    data object Right : PinAttempt

    data object Wrong : PinAttempt

    /** No PIN is taken for [wait]. */
    data class Locked(val wait: Duration) : PinAttempt
}

/**
 * Slows down guessing PINs: after [TRIES] wrong ones in a row an account takes none for
 * [FIRST_WAIT], twice as long after each [TRIES] more, up to [LONGEST_WAIT]. A right PIN starts
 * over. Kept in memory, one for the whole app.
 */
@SingleIn(AppScope::class)
@Inject
class PinAttempts(
    private val timeSource: TimeSource.WithComparableMarks = TimeSource.Monotonic,
) {

    companion object {
        private const val TRIES = 5
        private val FIRST_WAIT = 30.seconds
        private val LONGEST_WAIT = 15.minutes

        /** Doubling stops here (well past [LONGEST_WAIT]), so the factor can't overflow. */
        private const val MOST_DOUBLINGS = 10
    }

    /** An account's wrong tries in a row, and until when it takes no more. */
    private data class Failures(val count: Int, val lockedUntil: ComparableTimeMark?)

    private val failures = mutableMapOf<AccountKey, Failures>()

    /** How long [account] takes no PIN; null: it takes one now. */
    @Synchronized
    fun lockedFor(account: AccountKey): Duration? {
        val until = failures[account]?.lockedUntil ?: return null
        return (-until.elapsedNow()).takeIf { left -> left.isPositive() }
    }

    /** One try for [account]: [matches] is only asked when it isn't locked. */
    @Synchronized
    fun attempt(account: AccountKey, matches: () -> Boolean): PinAttempt {
        lockedFor(account)?.let { wait -> return PinAttempt.Locked(wait) }
        if (matches()) {
            failures.remove(account)
            return PinAttempt.Right
        }
        val count = (failures[account]?.count ?: 0) + 1
        val wait = waitAfter(count)
        failures[account] = Failures(count, lockedUntil = wait?.let { timeSource.markNow() + it })
        return if (wait == null) PinAttempt.Wrong else PinAttempt.Locked(wait)
    }

    /** The wait the [count]th wrong try in a row brings; null: none. */
    private fun waitAfter(count: Int): Duration? {
        if (count % TRIES != 0) return null
        val doublings = (count / TRIES - 1).coerceAtMost(MOST_DOUBLINGS)
        return (FIRST_WAIT * (1 shl doublings)).coerceAtMost(LONGEST_WAIT)
    }
}
