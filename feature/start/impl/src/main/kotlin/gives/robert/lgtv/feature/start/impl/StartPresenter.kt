package gives.robert.lgtv.feature.start.impl

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.ai.api.LanguageModel
import gives.robert.lgtv.ai.api.ModelStatus
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.feature.serverselect.api.ServerSelect
import gives.robert.lgtv.feature.start.api.StartDestination
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import gives.robert.lgtv.ui.loading.LoadingPhrases
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.onEach
import kotlin.math.roundToInt
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.TimeSource

/**
 * Runs the boot animation and the [StartupCheck] at the same time, and only sets
 * [StartState.destination] when BOTH are done, so whichever is slower decides. It also starts the
 * on-device model's download (first launch), and waits for it after the log, showing its
 * progress; OK carries on without it (it keeps downloading in the background).
 *
 * ```
 *  animation  ███████████████████████░░░░   (~2.5 s, or until Skip)
 *  checks     ██████░░░░░░░░░░░░░░░░░░░░░   (fast: the animation decides)
 *  checks     ████████████████████████████████████  (slow: the checks decide)
 *                                        ▲ destination set here, at the later of the two
 * ```
 * If the check fails, it falls back to [StartDestination.AddServer] rather than getting stuck.
 */
@ContributesIntoMap(AppScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(StartPresenter::class)
@Inject
class StartPresenter(
    private val check: StartupCheck,
    private val model: LanguageModel,
    phrases: LoadingPhrases = DefaultLoadingPhrases(),
    private val timing: BootTiming = BootTiming(),
    /** Measures the animation's time. Tests pass the test scheduler's virtual time (testScheduler.timeSource). */
    private val timeSource: TimeSource.WithComparableMarks = TimeSource.Monotonic,
) : StatefulPresenter<StartEvent, StartState, StartPresenter.Internal>(Internal(lines = BootLines.pick(phrases))) {

    /**
     * Everything the presenter tracks: the boot log [lines], [done] lines typed plus [typed]
     * characters of the next, whether OK [skipped] the animation, and the [destination] once decided.
     */
    data class Internal(
        val lines: List<String>,
        val done: Int = 0,
        val typed: Int = 0,
        val skipped: Boolean = false,
        val destination: StartDestination? = null,
        /** Waiting for the model's download (after the log and checks), and how it's going. */
        val waitingForModel: Boolean = false,
        val modelStatus: ModelStatus = ModelStatus.NotDownloaded,
    )

    /** OK while waiting for the download: go on without it. */
    private val stopWaiting = MutableStateFlow(false)

    // ── Start ──────────────────────────────────────────────────────────────────────────────────────

    /** Background work, by key. */
    private enum class Work { Boot }

    private val onSkip: () -> Unit = { sink(StartEvent.Skip) }

    override suspend fun PresenterScope<Internal>.onStart() {
        // Launched, not awaited: onStart has to return so Skip events can be handled while it types.
        // Once: the boot log doesn't replay if this screen is ever shown again.
        launchOnce(Work.Boot) { boot() }
    }

    // ── Self mutations ─────────────────────────────────────────────────────────────────────────────

    /** Types the log and runs the checks together, then goes wherever the checks say. */
    private suspend fun PresenterScope<Internal>.boot() {
        // First, so it downloads while the log types (and in the background afterwards).
        model.startDownload()
        val destination = coroutineScope {
            // Start the checks first, so they run while the log types.
            val checked = async {
                // A failed check (no network, bad data) shouldn't strand the user here: add a server.
                runCatching { check.destination() }.getOrDefault(StartDestination.AddServer)
            }
            typeOut(internalState.lines)
            checked.await()
        }
        waitForModel()
        updateInternal { copy(destination = destination) }
        // Replace the stack, so Back can't return to the boot screen. Signed in: Main, with the
        // server list behind it (Back from Main goes there). Home means the check already started
        // the session; without one, Main sends you on to the server list itself.
        when (destination) {
            StartDestination.AddServer -> navigator.goTo(ServerAdd())
            StartDestination.SelectServer -> navigator.goTo(Accounts)
            StartDestination.Home -> navigator.goTo(Main())
        }
    }

    /**
     * Plays the log by the clock: each tick works out where the log should be after the time passed,
     * so a slow device skips characters instead of stretching the animation. Ends after the whole
     * timeline (every line, its pause, then the end pause), or at once on Skip.
     */
    private suspend fun PresenterScope<Internal>.typeOut(lines: List<String>) {
        suspend fun onProgress(done: Int, typed: Int) = updateInternal { copy(done = done, typed = typed) }
        val start = timeSource.markNow()
        val lineTimes = lines.map(timing::lineTime)
        val total = timing.total(lines)
        while (true) {
            val elapsed = start.elapsedNow()
            if (internalState.skipped || elapsed >= total) return onProgress(lines.size, 0)
            // Walk the timeline: whole lines first, then characters into the current one.
            var rest = elapsed
            var done = 0
            while (done < lines.size && rest >= lineTimes[done]) {
                rest -= lineTimes[done]
                done++
            }
            val typed = if (done < lines.size) (rest / timing.perCharacter).toInt().coerceAtMost(lines[done].length) else 0
            onProgress(done, typed)
            delay(FRAME)
        }
    }

    /** Waits until the model is on the box (or failed), showing the download; OK stops waiting. */
    private suspend fun PresenterScope<Internal>.waitForModel() {
        updateInternal { copy(waitingForModel = true, modelStatus = model.status.value) }
        model.status
            .onEach { status -> updateInternal { copy(modelStatus = status) } }
            .combine(stopWaiting) { status, stop -> stop || (status != ModelStatus.NotDownloaded && status !is ModelStatus.Downloading) }
            .first { done -> done }
        updateInternal { copy(waitingForModel = false) }
    }

    // ── Events in ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: StartEvent) {
        when (event) {
            StartEvent.Skip -> if (internalState.waitingForModel) stopWaiting.value = true else updateInternal { copy(skipped = true) }
        }
    }

    // ── Internal state out ─────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState() = StartState(
        lines = lines,
        done = done,
        typed = typed,
        destination = destination,
        download = if (waitingForModel) downloadOf(modelStatus) else null,
        onSkip = onSkip,
    )

    /** "Getting Gemma 3 1B ready for spoken search: 42% of 722 MB". */
    private fun downloadOf(status: ModelStatus): DownloadProgress {
        val fraction = (status as? ModelStatus.Downloading)?.fraction ?: 0f
        val megabytes = model.downloadBytes / 1_000_000
        return DownloadProgress(
            label = "Getting ${model.displayName} ready for spoken search: ${(fraction * 100).roundToInt()}% of $megabytes MB",
            fraction = fraction,
            hint = "Press OK to carry on: it keeps downloading in the background",
        )
    }

    private companion object {
        /** How often progress is updated: about once a frame. */
        val FRAME = 16.milliseconds
    }
}
