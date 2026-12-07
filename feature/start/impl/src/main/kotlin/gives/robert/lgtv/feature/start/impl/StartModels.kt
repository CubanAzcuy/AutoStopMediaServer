package gives.robert.lgtv.feature.start.impl

import gives.robert.lgtv.feature.start.api.StartDestination
import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds

/**
 * What the start screen shows: the boot log, [done] lines typed plus [typed] characters of the next.
 * [destination] is null until both the animation and the startup checks have finished.
 */
data class StartState(
    val lines: List<String> = emptyList(),
    val done: Int = 0,
    val typed: Int = 0,
    val destination: StartDestination? = null,
    /** The on-device model downloading, shown once the log is done (null: not waiting for it). */
    val download: DownloadProgress? = null,
    /** OK pressed: finish the animation now (the checks still have to finish), or stop waiting for the download. */
    val onSkip: () -> Unit = {},
) : UiState

/** The model's download: [label] ("Getting Gemma 3 1B ready… 42% of 722 MB"), [fraction] 0–1, and the [hint] (OK carries on). */
data class DownloadProgress(val label: String, val fraction: Float, val hint: String)

sealed interface StartEvent : UiEvent {
    /** OK pressed: finish the animation now (the checks still have to finish), or stop waiting for the download. */
    data object Skip : StartEvent
}

/** The boot log's timeline: per character, the pause after each line, and the pause at the end (~2.5 s in all). */
data class BootTiming(
    val perCharacter: Duration = 8.milliseconds,
    val linePause: Duration = 90.milliseconds,
    val endPause: Duration = 400.milliseconds,
) {
    /** How long [line] takes: its characters typed, then the pause after it. */
    fun lineTime(line: String): Duration = perCharacter * line.length + linePause

    /** The whole log: every line, then the end pause. */
    fun total(lines: List<String>): Duration = lines.fold(endPause) { sum, line -> sum + lineTime(line) }
}
