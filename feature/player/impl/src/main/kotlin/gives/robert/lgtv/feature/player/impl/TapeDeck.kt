package gives.robert.lgtv.feature.player.impl

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** What [TapeDeck] runs: a video that plays faster, or steps back. */
internal interface Tape {
    /** Where it is now, in ms. */
    val positionMs: Long

    /** Set while it runs fast: play / pause (the remote's too) then calls this instead. */
    var onPlayWhileScanning: (() -> Unit)?

    fun fastForward(speed: Float)
    fun startRewind()
    fun rewindTo(positionMs: Long)
    fun playNormally(paused: Boolean = false)
}

/**
 * Rewind and fast forward, like a tape's: fast forward plays faster; rewind (a player can't play
 * backwards) pauses and steps the picture back every [TICK_MS]. Runs in [scope].
 */
internal class TapeDeck(private val tape: Tape, private val scope: CoroutineScope) {

    companion object {
        /** How often rewinding moves the picture back. */
        private const val TICK_MS = 300L
    }

    private val _scan = MutableStateFlow<TapeScan?>(null)

    /** How it's running; null when playing normally. */
    val scan: StateFlow<TapeScan?> = _scan.asStateFlow()

    private var rewinding: Job? = null

    /** Rewind or fast forward pressed: the next speed that way (see [TapeScan.after]). */
    fun press(direction: TapeDirection) = run(TapeScan.after(_scan.value, direction))

    fun playNormally() = run(null)

    private fun run(scan: TapeScan?) {
        rewinding?.cancel()
        _scan.value = scan
        tape.onPlayWhileScanning = if (scan == null) null else ::playNormally
        when (scan?.direction) {
            null -> tape.playNormally()
            TapeDirection.FAST_FORWARD -> tape.fastForward(scan.speed)
            TapeDirection.REWIND -> {
                tape.startRewind()
                rewinding = scope.launch { rewind(scan.speed) }
            }
        }
    }

    /** Back to the start at [speed], then stops there, paused, like a tape. */
    private suspend fun rewind(speed: Float) {
        // Its own count: each seek lands on the nearest whole picture, not exactly here.
        var rewoundTo = tape.positionMs
        while (rewoundTo > 0) {
            delay(TICK_MS)
            rewoundTo -= (TICK_MS * speed).toLong()
            tape.rewindTo(rewoundTo)
        }
        _scan.value = null
        tape.onPlayWhileScanning = null
        tape.playNormally(paused = true)
        tape.rewindTo(0)
    }
}
