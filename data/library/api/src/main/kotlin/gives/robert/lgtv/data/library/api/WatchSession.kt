package gives.robert.lgtv.data.library.api

/** Where a session's watching stands: the one thing pages observe from the [WatchClock]. */
sealed interface WatchSession {

    /** Watching is allowed. [minutesLeft]: a timed account's minutes left; null: no time limit. */
    data class Active(val minutesLeft: Int?) : WatchSession

    /** A timed account's time is over, for [reason]: the "Time's up" popup shows until OK ends the session. */
    data class Ended(val reason: EndReason) : WatchSession

    companion object {
        /** Every account that isn't timed: always this. */
        val Unlimited: WatchSession = Active(minutesLeft = null)
    }
}

/** Why a timed session ended. */
enum class EndReason {
    /** The time picked at sign-in is used up. */
    NO_TIME_LEFT,

    /** Some time is left, but nothing is short enough to fit in it. */
    NOTHING_FITS,
}
