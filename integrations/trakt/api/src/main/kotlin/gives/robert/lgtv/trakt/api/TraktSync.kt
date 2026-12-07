package gives.robert.lgtv.trakt.api

import gives.robert.lgtv.storage.api.AccountKey

/**
 * What the library sends to Trakt and reads back, for one account. An account that isn't linked
 * does nothing; Trakt being unreachable is logged, never thrown (watching goes on without it).
 */
interface TraktSync {
    /** Whether [account] is linked (nothing else here does anything if not). */
    suspend fun isLinked(account: AccountKey): Boolean

    /** Playing [media] started, paused or stopped at [progressPercent] (0–100). */
    suspend fun scrobble(account: AccountKey, action: ScrobbleAction, media: TraktMedia, progressPercent: Double)

    /** Marked watched (or not) by hand. */
    suspend fun setWatched(account: AccountKey, media: TraktMedia, watched: Boolean)

    /** What [account] has watched on Trakt (asked again every few minutes); nothing when not linked. */
    suspend fun watched(account: AccountKey): TraktWatched
}
