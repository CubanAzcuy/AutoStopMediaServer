package gives.robert.lgtv.sdk.api.library

import kotlin.time.Duration

/**
 * Where playback is, for the server: it keeps the resume point (and marks the item watched near
 * the end) from these. Sent when playback starts, every few seconds and on pause / play while it
 * runs, and once when it stops.
 *
 * - [versionId] / [audioId] / [subtitleId]: what's playing (ids from [MediaItem.versions]).
 * - [stream]: the stream being played (its method and the server's play session).
 */
data class PlaybackReport(
    val itemId: String,
    val event: PlaybackEvent,
    val position: Duration,
    val duration: Duration?,
    val paused: Boolean,
    val stream: PlaybackStream,
    val versionId: String?,
    val audioId: String?,
    val subtitleId: String?,
)

/** Which moment of playback a [PlaybackReport] is. */
enum class PlaybackEvent { STARTED, PROGRESS, STOPPED }
