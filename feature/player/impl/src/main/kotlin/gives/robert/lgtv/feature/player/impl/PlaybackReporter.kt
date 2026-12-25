package gives.robert.lgtv.feature.player.impl

import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import kotlin.time.Duration

/**
 * What the server is told about playback: one play session at a time, started by the first
 * [playing] of a stream and ended by [stop] (or by another stream taking its place). The
 * repository sends the reports in the session's scope, so the last one goes as the screen does.
 * The events in the reports passed in don't matter: each is set here.
 */
internal class PlaybackReporter(private val library: LibraryRepository) {
    /** The play session as last reported; null: none is open. */
    private var open: PlaybackReport? = null

    /** [now] is what's playing: starts its play session (ending another's), or says where it is. */
    fun playing(now: PlaybackReport) {
        switchingTo(now.stream, now.position)
        send(now.copy(event = if (open == null) PlaybackEvent.STARTED else PlaybackEvent.PROGRESS))
    }

    /** Other tracks on the same stream: says so, if its session is open. */
    fun changed(now: PlaybackReport) {
        if (open?.stream == now.stream) send(now.copy(event = PlaybackEvent.PROGRESS))
    }

    /** Paused or playing again, at [position]. */
    fun paused(position: Duration, paused: Boolean) {
        open?.let { last -> send(last.copy(event = PlaybackEvent.PROGRESS, position = position, paused = paused)) }
    }

    /** [stream] is about to play: an open session of another one ends at [position]. */
    fun switchingTo(stream: PlaybackStream, position: Duration) {
        if (open != null && open?.stream != stream) stop(position)
    }

    /** Ends the open session, if any, at [position]. */
    fun stop(position: Duration) {
        open?.let { last -> library.reportPlayback(last.copy(event = PlaybackEvent.STOPPED, position = position, paused = true)) }
        open = null
    }

    private fun send(report: PlaybackReport) {
        open = report
        library.reportPlayback(report)
    }
}
