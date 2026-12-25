package gives.robert.lgtv.trakt.impl

import gives.robert.lgtv.trakt.api.ScrobbleAction
import gives.robert.lgtv.trakt.api.TraktMedia
import gives.robert.lgtv.trakt.api.TraktWatched

/**
 * Trakt's HTTP API (TraktClient): device-code sign-in, scrobbling and watch history. Only
 * DefaultTrakt uses it; the rest of the app sees TraktAccounts and TraktSync. Every call throws
 * [TraktException] when Trakt can't be reached or says no.
 */
interface TraktApi {
    /** Whether this build has a Trakt API app (its id and secret); without one nothing can sign in. */
    val configured: Boolean

    /** Step 1 of sign-in. Show the user [TraktDeviceCode.userCode] at [TraktDeviceCode.verificationUrl]. */
    suspend fun startDeviceAuth(): TraktDeviceCode

    /** Step 2: the tokens once the user has approved; null while they haven't yet. [TraktSlowDownException]: poll less often. */
    suspend fun pollDeviceAuth(code: TraktDeviceCode): TraktTokens?

    /** New tokens from a [refreshToken]. [TraktRevokedException] when it no longer works. */
    suspend fun refresh(refreshToken: String): TraktTokens

    /** The signed-in Trakt user's name. */
    suspend fun username(accessToken: String): String

    /** Scrobble start / pause / stop. [progressPercent] is 0-100; stopping at 80%+ marks it watched. */
    suspend fun scrobble(accessToken: String, action: ScrobbleAction, media: TraktMedia, progressPercent: Double)

    /** Adds plays to the watch history (marked watched by hand). */
    suspend fun addToHistory(accessToken: String, media: List<TraktMedia>)

    /** Takes them out of the watch history (marked unwatched by hand). */
    suspend fun removeFromHistory(accessToken: String, media: List<TraktMedia>)

    /** Everything the user has watched: movies, and shows' episodes. */
    suspend fun watched(accessToken: String): TraktWatched
}
