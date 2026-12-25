package gives.robert.lgtv.data.library.api

import kotlin.time.Duration
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds

/**
 * How much over the time left a title may run and still be offered: a 1 h 39 m film with 1 h 30 m
 * left is fine. Grows with the time left, between [POINTS] in a straight line; past the last, each
 * doubling of the time adds the last two graces together (Fibonacci-like: 15, 28, 43…).
 */
object TimeGrace {
    /** With this much time left, or less, a timed account can no longer go backwards (see [canRewind]). */
    val REWIND_BUFFER = 5.minutes

    /** Time left (minutes) → grace (minutes). */
    private val POINTS = listOf(
        0 to 0,
        10 to 2,
        15 to 3,
        30 to 5,
        60 to 7,
        90 to 9,
        105 to 11,
        120 to 13,
        180 to 15,
    )

    /**
     * Whether playback may go back to an earlier position. A title that's playing may finish after
     * the time is up, so rewinding near the end, over and over, would stretch the limit: a timed
     * account can only rewind while more than [REWIND_BUFFER] is left. Untimed accounts always can.
     */
    fun canRewind(session: WatchSession): Boolean = when (session) {
        is WatchSession.Active -> session.minutesLeft?.let { left -> left > REWIND_BUFFER.inWholeMinutes } ?: true
        is WatchSession.Ended -> false
    }

    /** The grace for [left]. */
    fun of(left: Duration): Duration {
        val minutes = left.inWholeSeconds / 60.0
        if (minutes <= 0) return Duration.ZERO
        val points = pointsUpTo(minutes)
        val upper = points.indexOfFirst { (at, _) -> at >= minutes }
        val (fromAt, fromGrace) = points[upper - 1]
        val (toAt, toGrace) = points[upper]
        val grace = fromGrace + (toGrace - fromGrace) * (minutes - fromAt) / (toAt - fromAt)
        return (grace * 60).toLong().seconds
    }

    /** [POINTS], continued past 3 h (doubling the time, Fibonacci the grace) until one is at or past [minutes]. */
    private fun pointsUpTo(minutes: Double): List<Pair<Double, Double>> {
        val points = POINTS.map { (at, grace) -> at.toDouble() to grace.toDouble() }.toMutableList()
        while (points.last().first < minutes) {
            val (lastAt, lastGrace) = points.last()
            val before = points[points.size - 2].second
            points += lastAt * 2 to lastGrace + before
        }
        return points
    }

    /** Whether something [length] long can start with [left] to go. */
    fun fits(length: Duration, left: Duration): Boolean = length <= left + of(left)
}
