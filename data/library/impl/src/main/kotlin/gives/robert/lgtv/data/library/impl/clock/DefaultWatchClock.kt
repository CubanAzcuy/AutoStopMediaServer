package gives.robert.lgtv.data.library.impl.clock

import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.data.library.api.TimeGrace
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
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.flow.updateAndGet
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

    /** What's been counted so far. */
    private data class Progress(
        /** The exact time left (the session shows it in whole minutes); null: not timed. */
        val timeLeft: Duration?,
        val lastPick: ComparableTimeMark,
        val used: Duration = Duration.ZERO,
        /** When the last report came while playing (null: not playing, or paused). */
        val playingSince: ComparableTimeMark? = null,
        /** A title is open in the player (playing or paused): it's let finish, and isn't idle. */
        val inTitle: Boolean = false,
    )

    companion object {
        private val CHECK_EVERY = 15.seconds

        /** A gap between reports longer than this isn't counted (paused in the background, a crash). */
        private val LONGEST_GAP = 60.seconds
    }

    private val allowance: Duration? = active.timeAllowance
    private val _session = MutableStateFlow(allowance?.let(::activeWith) ?: WatchSession.Unlimited)
    override val session: StateFlow<WatchSession> = _session.asStateFlow()

    /** Written from the main thread, read by [watch] on another: one value, changed with `update`. */
    private val progress = MutableStateFlow(Progress(timeLeft = allowance, lastPick = timeSource.markNow()))
    private val checks: Job? = if (allowance != null) sessionScope.launch { watch() } else null

    override fun fits(length: Duration): Boolean = progress.value.timeLeft?.let { left -> TimeGrace.fits(length, left) } ?: true

    /** Once the time's up, picking no longer puts off the idle sign-out. */
    override fun picked() {
        if (_session.value is WatchSession.Ended) return
        progress.update { it.copy(lastPick = timeSource.markNow()) }
    }

    override fun nothingFits() = endWith(EndReason.NOTHING_FITS)

    override fun stopped() {
        if (allowance == null) return
        val after = progress.updateAndGet { it.copy(inTitle = false, playingSince = null) }
        if (after.timeLeft == Duration.ZERO) endWith(EndReason.NO_TIME_LEFT)
    }

    override fun end(why: String) {
        if (allowance == null || !isCurrent()) return
        checks?.cancel()
        signInManager.signOut(why)
    }

    /** Counts the time since the last report while playing; a stop ends the counting (and, out of time, the session). */
    fun played(report: PlaybackReport) {
        if (allowance == null) return
        val now = timeSource.markNow()
        val after = progress.updateAndGet { before -> before.reported(report, now, allowance) }
        val left = after.timeLeft ?: return
        _session.update { current -> if (current is WatchSession.Active) activeWith(left) else current }
        if (!after.inTitle && left == Duration.ZERO) endWith(EndReason.NO_TIME_LEFT)
    }

    /** Where the counting stands after [report], which came at [now]. */
    private fun Progress.reported(report: PlaybackReport, now: ComparableTimeMark, allowance: Duration): Progress {
        val gap = playingSince?.let { since -> now - since }
        val total = if (gap != null && gap <= LONGEST_GAP) used + gap else used
        val inTitle = report.event != PlaybackEvent.STOPPED
        return copy(
            used = total,
            timeLeft = (allowance - total).coerceAtLeast(Duration.ZERO),
            lastPick = now,
            playingSince = now.takeIf { inTitle && !report.paused },
            inTitle = inTitle,
        )
    }

    private suspend fun watch() {
        while (true) {
            delay(CHECK_EVERY)
            if (!isCurrent()) return
            val now = progress.value
            when {
                now.inTitle -> Unit
                // Before the time check: an ended session nobody presses OK on is signed out too.
                now.lastPick.elapsedNow() >= WatchClock.IDLE_LIMIT ->
                    end("Signed out after ${WatchClock.IDLE_LIMIT.inWholeMinutes} minutes without picking anything")
                now.timeLeft == Duration.ZERO -> endWith(EndReason.NO_TIME_LEFT)
            }
        }
    }

    /** The time's up: the session turns Ended (once; the first reason stays). */
    private fun endWith(reason: EndReason) {
        if (allowance == null || !isCurrent()) return
        _session.update { current -> if (current is WatchSession.Active) WatchSession.Ended(reason) else current }
    }

    /** Active with [left] in whole minutes, rounded up: it reads 0 only when nothing's left. */
    private fun activeWith(left: Duration) =
        WatchSession.Active(minutesLeft = (left + 1.minutes - 1.milliseconds).inWholeMinutes.toInt())

    private fun isCurrent(): Boolean = signInManager.signedIn.value?.active === active
}
