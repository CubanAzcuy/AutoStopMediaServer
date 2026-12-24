package gives.robert.lgtv.feature.start.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation3.runtime.NavKey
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
import gives.robert.lgtv.feature.start.api.StartDestination
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedOnceEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import gives.robert.lgtv.ui.loading.LoadingPhrases
import kotlin.math.roundToInt
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.TimeSource
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first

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
    private val phrases: LoadingPhrases = DefaultLoadingPhrases(),
    private val timing: BootTiming = BootTiming(),
    /** Measures the animation's time. Tests pass the test scheduler's virtual time (testScheduler.timeSource). */
    private val timeSource: TimeSource.WithComparableMarks = TimeSource.Monotonic,
) : Presenter<StartEvent, StartState> {

    companion object {
        /** How often progress is updated: about once a frame. */
        private val FRAME = 16.milliseconds
    }

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<StartState, StartEvent> {
        val lines = rememberRetained { BootLines.pick(phrases) }
        var typed by rememberRetained { mutableStateOf(Typed()) }
        var destination by rememberRetained { mutableStateOf<StartDestination?>(null) }
        var waitingForModel by rememberRetained { mutableStateOf(false) }
        // OK: first finishes the animation, then (waiting for the download) goes on without it.
        val skipped = rememberRetained { MutableStateFlow(false) }
        val stopWaiting = rememberRetained { MutableStateFlow(false) }
        val modelStatus by model.status.collectAsStateWithLifecycle()

        // Once: the boot log doesn't replay if this screen is ever shown again.
        StartedOnceEffect {
            // First, so it downloads while the log types (and in the background afterwards).
            model.startDownload()
            val decided = coroutineScope {
                // The checks run while the log types. A failed one (no network, bad data) shouldn't
                // strand the user here: add a server.
                val checked = async { runCatching { check.destination() }.getOrDefault(StartDestination.AddServer) }
                typeOut(lines, skipped) { progress -> typed = progress }
                checked.await()
            }
            waitingForModel = true
            waitForModel(stopWaiting)
            waitingForModel = false
            destination = decided
            // Replaces the stack, so Back can't return to the boot screen. Home means the check
            // already started the session; without one, Main sends you on to the accounts itself.
            navigator.goTo(
                when (decided) {
                    StartDestination.AddServer -> ServerAdd()
                    StartDestination.SelectServer -> Accounts
                    StartDestination.Home -> Main()
                },
            )
        }

        val eventSink = rememberEventSink<StartEvent> { event ->
            when (event) {
                StartEvent.Skip -> if (waitingForModel) stopWaiting.value = true else skipped.value = true
            }
        }

        return Screen(
            StartState(
                lines = lines,
                done = typed.lines,
                typed = typed.characters,
                destination = destination,
                download = if (waitingForModel) downloadOf(modelStatus) else null,
            ),
            eventSink,
        )
    }

    /** How far the log has got: whole [lines], then [characters] of the next. */
    private data class Typed(val lines: Int = 0, val characters: Int = 0)

    /**
     * Plays the log by the clock: each tick works out where the log should be after the time passed,
     * so a slow device skips characters instead of stretching the animation. Ends after the whole
     * timeline (every line, its pause, then the end pause), or at once when [skipped].
     */
    private suspend fun typeOut(lines: List<String>, skipped: StateFlow<Boolean>, onProgress: (Typed) -> Unit) {
        val start = timeSource.markNow()
        val lineTimes = lines.map(timing::lineTime)
        val total = timing.total(lines)
        while (true) {
            val elapsed = start.elapsedNow()
            if (skipped.value || elapsed >= total) return onProgress(Typed(lines.size))
            // Walk the timeline: whole lines first, then characters into the current one.
            var rest = elapsed
            var done = 0
            while (done < lines.size && rest >= lineTimes[done]) {
                rest -= lineTimes[done]
                done++
            }
            val characters = if (done < lines.size) (rest / timing.perCharacter).toInt().coerceAtMost(lines[done].length) else 0
            onProgress(Typed(done, characters))
            delay(FRAME)
        }
    }

    /** Waits until the model is on the box (or failed), or OK stops waiting. */
    private suspend fun waitForModel(stopWaiting: StateFlow<Boolean>) {
        model.status
            .combine(stopWaiting) { status, stop -> stop || (status != ModelStatus.NotDownloaded && status !is ModelStatus.Downloading) }
            .first { done -> done }
    }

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
}
