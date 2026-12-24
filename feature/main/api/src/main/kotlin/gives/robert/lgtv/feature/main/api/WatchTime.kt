package gives.robert.lgtv.feature.main.api

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.navigation.Navigator

/**
 * A timed account's time, for a presenter: whether it's [timed] at all, its [minutesLeft] (null: not
 * timed), why it's up ([timeUp]; null while it isn't), and [confirmTimeUp] for OK on "Time's up".
 */
@Stable
data class WatchTime(
    val timed: Boolean,
    val minutesLeft: Int?,
    val timeUp: EndReason?,
    val confirmTimeUp: () -> Unit,
)

/** Follows [clock] while the screen is shown. OK on "Time's up" ends the session and goes to Accounts. */
@Composable
fun rememberWatchTime(clock: WatchClock, navigator: Navigator): WatchTime {
    val session by clock.session.collectAsStateWithLifecycle()
    val confirmTimeUp: () -> Unit = remember(clock, navigator) {
        {
            (clock.session.value as? WatchSession.Ended)?.let { ended ->
                clock.end(ended.reason.timeUpEnding())
                navigator.goTo(Accounts)
            }
        }
    }
    return when (val now = session) {
        WatchSession.Unlimited -> WatchTime(timed = false, minutesLeft = null, timeUp = null, confirmTimeUp)
        is WatchSession.Active -> WatchTime(timed = true, now.minutesLeft, timeUp = null, confirmTimeUp)
        is WatchSession.Ended -> WatchTime(timed = true, minutesLeft = 0, now.reason, confirmTimeUp)
    }
}
