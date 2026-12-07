package gives.robert.lgtv.feature.main.api

import gives.robert.lgtv.data.library.api.EndReason

/**
 * What the "Time's up" popup says, for the pages a timed account browses (Home, the title
 * overview, the grid's search). Each watches WatchClock.session and shows it on Ended; its OK
 * ends the session with [timeUpEnding] and goes to Accounts.
 */
fun EndReason.timeUpMessage(): String = when (this) {
    EndReason.NO_TIME_LEFT -> "There's no time left to watch."
    EndReason.NOTHING_FITS -> "Nothing is short enough to fit in the time left."
}

/** Why the session ended, for the Accounts screen. */
fun EndReason.timeUpEnding(): String = "Time's up. ${timeUpMessage()}"
