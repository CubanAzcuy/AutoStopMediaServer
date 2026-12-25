package gives.robert.lgtv.data.library.impl.watching

import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.storage.api.AccountItemStore
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.StoredProgress
import kotlin.time.Duration.Companion.milliseconds

/**
 * A sub account's watching, kept on this TV only ([items], as [account]): it signs in as its
 * parent, so the server's resume points and watched marks are the parent's. Playback isn't
 * reported to the server (the parent's progress stays theirs); every title's watched state and
 * resume point are this account's (none until it watches); Continue watching is its own.
 *
 * Watches are counted (for "watched more than once"): reaching [FINISHED_FRACTION] of a title is
 * a watch, at most once per title in a sign-in (this object lives as long as it), and not when it
 * was started already past that point.
 */
internal class LocalWatching(
    private val items: AccountItemStore,
    private val account: AccountKey,
) : Watching {

    companion object {
        /** Watched this far through (of its length), it's watched, and counts as a watch (as Jellyfin does). */
        private const val FINISHED_FRACTION = 0.9

        /**
         * Stopped before this, it doesn't count as started: nothing is saved, so an older resume
         * point stays (a quick look, or "Start over" left at once, doesn't lose your place).
         */
        private const val STARTED_MS = 30_000L

        /** Titles in Continue watching. */
        private const val CONTINUE_WATCHING_SIZE = 20
    }

    /** Titles counted as a watch in this sign-in. */
    private val counted = mutableSetOf<String>()

    /** Titles started already past [FINISHED_FRACTION] in this sign-in: not counted. */
    private val startedPastEnd = mutableSetOf<String>()

    override suspend fun adjust(titles: List<MediaItem>): List<MediaItem> {
        val progress = items.progress(account)
        return titles.map { title -> title.watched(progress) }
    }

    override suspend fun continueWatching(): List<String> =
        items.inProgress(account, CONTINUE_WATCHING_SIZE).map { saved -> saved.itemId }

    override suspend fun report(report: PlaybackReport): ApiResult<Unit> {
        val position = report.position.inWholeMilliseconds
        val finished = report.duration?.let { length -> position >= length.inWholeMilliseconds * FINISHED_FRACTION } ?: false
        if (report.event == PlaybackEvent.STARTED) {
            if (finished) startedPastEnd += report.itemId else startedPastEnd -= report.itemId
            return ApiResult.Content(Unit)
        }
        if (finished || position >= STARTED_MS) items.saveProgress(account, report.itemId, if (finished) 0 else position, played = finished)
        if (finished && report.itemId !in startedPastEnd && counted.add(report.itemId)) items.addWatch(account, report.itemId)
        return ApiResult.Content(Unit)
    }

    override suspend fun setPlayed(itemId: String, played: Boolean): ApiResult<Unit> {
        items.saveProgress(account, itemId, positionMs = 0, played = played)
        return ApiResult.Content(Unit)
    }

    /** This account's watched state and resume point in place of the server's (the parent's). */
    private fun MediaItem.watched(progress: Map<String, StoredProgress>): MediaItem {
        val saved = progress[id]
        return copy(
            userData = userData.copy(
                played = saved?.played ?: false,
                resumePosition = saved?.positionMs?.takeIf { position -> position > 0 && !saved.played }?.milliseconds,
            ),
        )
    }
}
