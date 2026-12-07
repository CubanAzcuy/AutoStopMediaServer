package gives.robert.lgtv.data.library.impl.watching

import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlaybackReport

/**
 * Whose watching an account sees: resume points, watched marks, Continue watching. The owner's
 * are the server's ([ServerWatching]); a sub account signs in as its parent, so its own are kept
 * on this TV ([LocalWatching]).
 */
internal interface Watching {
    /** [titles] with this account's watched marks and resume points. */
    suspend fun adjust(titles: List<MediaItem>): List<MediaItem>

    /** This account's own Continue watching (ids, most recent first); null: the server's shelf is this account's. */
    suspend fun continueWatching(): List<String>?

    suspend fun setPlayed(itemId: String, played: Boolean): ApiResult<Unit>

    suspend fun report(report: PlaybackReport): ApiResult<Unit>
}
