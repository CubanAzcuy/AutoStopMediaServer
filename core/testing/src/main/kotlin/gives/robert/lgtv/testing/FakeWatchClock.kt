package gives.robert.lgtv.testing

import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.data.library.api.TimeGrace
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.data.library.api.WatchSession
import kotlinx.coroutines.flow.MutableStateFlow
import kotlin.time.Duration

/**
 * The one [WatchClock] for tests: [left] is the time left (null: not timed); set [session] to
 * end it; [ended] records why it ended, [stops] how often [stopped] was called. What fits follows
 * the real clock's [TimeGrace].
 */
class FakeWatchClock(private val left: Duration? = null) : WatchClock {
    override val session = MutableStateFlow(
        left?.let { WatchSession.Active(minutesLeft = it.inWholeMinutes.toInt()) } ?: WatchSession.Unlimited,
    )
    val ended = mutableListOf<String>()
    var picks = 0
        private set
    var stops = 0
        private set

    override fun fits(length: Duration): Boolean = left?.let { TimeGrace.fits(length, it) } ?: true

    override fun picked() {
        picks++
    }

    override fun nothingFits() {
        session.value = WatchSession.Ended(EndReason.NOTHING_FITS)
    }

    override fun stopped() {
        stops++
    }

    override fun end(why: String) {
        ended += why
    }
}
