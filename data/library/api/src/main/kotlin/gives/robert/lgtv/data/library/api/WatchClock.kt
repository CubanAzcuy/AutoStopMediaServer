package gives.robert.lgtv.data.library.api

import kotlinx.coroutines.flow.StateFlow
import kotlin.time.Duration

/**
 * A timed sub account's time: what's left of the time picked at sign-in. Only watching uses it
 * (browsing is free), but [IDLE_LIMIT] without picking anything ends the session too. When the
 * time's up, the title playing finishes, then [session] turns [WatchSession.Ended]; with no OK on
 * "Time's up" for [IDLE_LIMIT], the session is signed out anyway. For every other account
 * [session] stays [WatchSession.Unlimited].
 */
interface WatchClock {
    /** Active (with the minutes left) or Ended (and why): the one stream pages observe. */
    val session: StateFlow<WatchSession>

    /** Whether [length] (what's left of a title) fits in the time left, with a little grace (1 h 39 m fits 1 h 30 m); always true when not timed. */
    fun fits(length: Duration): Boolean

    /** Something was picked (a page opened, a title played): the idle clock starts again. */
    fun picked()

    /**
     * Home found nothing short enough for the time left: [session] turns Ended
     * ([EndReason.NOTHING_FITS]). Only Home can tell, since the clock doesn't know the library.
     */
    fun nothingFits()

    /**
     * Nothing is playing any more (the player went away without a final report): clears that a
     * title is open and playing, without adding time, so a lost STOPPED can't leave the clock
     * stuck "in a title".
     */
    fun stopped()

    /** Ends a timed session now, saying [why] (leaving, idle, OK on "Time's up"). */
    fun end(why: String)

    companion object {
        /** On Home this long without picking anything: signed out. */
        val IDLE_LIMIT: Duration = Duration.parse("15m")
    }
}
