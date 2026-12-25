package gives.robert.lgtv.feature.moviedetails.impl

import gives.robert.lgtv.data.library.api.TimeGrace
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.sdk.api.library.MediaItem
import kotlin.time.Duration

// A timed account's lengths and what's said when something doesn't fit or would go back, for both title pages.

/** What's left of this to watch from [from] (null: the start); null when its length isn't known. */
internal fun MediaItem.lengthFrom(from: Duration?): Duration? =
    runtime?.let { length -> (length - (from ?: Duration.ZERO)).coerceAtLeast(Duration.ZERO) }

/** Why something [length] long (null: unknown) can't start with [minutesLeft] to go. */
internal fun doesntFitNote(length: Duration?, minutesLeft: Int?): String =
    if (length == null) "Length unknown: can't play on a timed account"
    else "Needs ${length.inWholeMinutes} min, only ${minutesLeft ?: 0} min left"

/**
 * Why a title stopped at [resume] can't start at [startMs]: that's earlier, and rewind is off (the
 * player's rule, [TimeGrace.canRewind]). Null when it can.
 */
internal fun rewindRefusal(session: WatchSession, startMs: Long, resume: Duration?): String? {
    if (resume == null || startMs >= resume.inWholeMilliseconds || TimeGrace.canRewind(session)) return null
    return when (session) {
        is WatchSession.Ended -> "Rewind is off: time's up"
        is WatchSession.Active -> "Rewind is off: less than ${TimeGrace.REWIND_BUFFER.inWholeMinutes} minutes left"
    }
}
