package gives.robert.lgtv.data.library.impl.clock

import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionCoroutineScope
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.sdk.session.timeAllowance
import kotlin.time.ComparableTimeMark
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TimeSource
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/**
 * [WatchClock] for the session: counts time while playing (from the player's reports), and checks
 * every [CHECK_EVERY] whether the time's up (and nothing's playing) or it's been idle too long.
 * Its checks stop once this session isn't the signed-in one.
 */
@SingleIn(SessionScope::class)
@ContributesBinding(SessionScope::class)
@Inject
class DefaultWatchClock(
    private val active: AccountSession,
    private val signInManager: SignInManager,
    /** The session's: the checks stop when it ends. */
    @SessionCoroutineScope private val sessionScope: CoroutineScope,
    /** Measures time passing (tests pass a TestTimeSource). */
    private val timeSource: TimeSource.WithComparableMarks = TimeSource.Monotonic,
) : WatchClock {

    companion object {
        private val CHECK_EVERY = 15.seconds

        /** A gap between reports longer than this isn't counted (paused in the background, a crash). */
        private val LONGEST_GAP = 60.seconds
    }

    private val allowance: Duration? = active.timeAllowance
    private val _session = MutableStateFlow(allowance?.let(::activeWith) ?: WatchSession.Unlimited)
    override val session: StateFlow<WatchSession> = _session.asStateFlow()

    private var used = Duration.ZERO
    /** The exact time left (the session shows it in whole minutes); null: not timed. */
    private var timeLeft: Duration? = allowance
    private var lastPick: ComparableTimeMark = timeSource.markNow()
    /** When the last report came while playing (null: not playing, or paused). */
    private var playingSince: ComparableTimeMark? = null
    /** A title is open in the player (playing or paused): it's let finish, and isn't idle. */
    private var inTitle = false
    private val checks: Job? = if (allowance != null) sessionScope.launch { watch() } else null

    override fun fits(length: Duration): Boolean = timeLeft?.let { left -> TimeGrace.fits(length, left) } ?: true

    override fun picked() {
        lastPick = timeSource.markNow()
    }

    override fun nothingFits() = endWith(EndReason.NOTHING_FITS)

    override fun end(why: String) {
        if (allowance == null || !isCurrent()) return
        checks?.cancel()
        signInManager.signOut(why)
    }

    /** Counts the time since the last report while playing; a stop ends the counting (and, out of time, the session). */
    fun played(report: PlaybackReport) {
        if (allowance == null) return
        val now = timeSource.markNow()
        val since = playingSince
        if (since != null) {
            val gap = now - since
            if (gap <= LONGEST_GAP) used += gap
            val left = (allowance - used).coerceAtLeast(Duration.ZERO)
            timeLeft = left
            if (_session.value is WatchSession.Active) _session.value = activeWith(left)
        }
        lastPick = now
        inTitle = report.event != PlaybackEvent.STOPPED
        playingSince = if (!inTitle || report.paused) null else now
        if (!inTitle && timeLeft == Duration.ZERO) endWith(EndReason.NO_TIME_LEFT)
    }

    private suspend fun watch() {
        while (true) {
            delay(CHECK_EVERY)
            if (!isCurrent()) return
            when {
                inTitle -> Unit
                timeLeft == Duration.ZERO -> endWith(EndReason.NO_TIME_LEFT)
                lastPick.elapsedNow() >= WatchClock.IDLE_LIMIT ->
                    end("Signed out after ${WatchClock.IDLE_LIMIT.inWholeMinutes} minutes without picking anything")
            }
        }
    }

    /** The time's up: the session turns Ended (once; the first reason stays). */
    private fun endWith(reason: EndReason) {
        if (allowance == null || !isCurrent()) return
        if (_session.value is WatchSession.Active) _session.value = WatchSession.Ended(reason)
    }

    /** Active with [left] in whole minutes, rounded up: it reads 0 only when nothing's left. */
    private fun activeWith(left: Duration) =
        WatchSession.Active(minutesLeft = (left + 1.minutes - 1.milliseconds).inWholeMinutes.toInt())

    private fun isCurrent(): Boolean = signInManager.signedIn.value?.active === active
}
