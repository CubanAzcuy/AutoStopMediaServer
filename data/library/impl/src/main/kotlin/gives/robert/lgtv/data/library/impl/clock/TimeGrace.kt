package gives.robert.lgtv.data.library.impl.clock

import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

/**
 * How much over the time left a title may run and still be offered: a 1 h 39 m film with 1 h 30 m
 * left is fine. Grows with the time left, between [POINTS] in a straight line; past the last, each
 * doubling of the time adds the last two graces together (Fibonacci-like: 15, 28, 43…).
 */
internal object TimeGrace {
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
