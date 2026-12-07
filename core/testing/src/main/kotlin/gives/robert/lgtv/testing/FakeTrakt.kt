package gives.robert.lgtv.testing

import gives.robert.lgtv.trakt.api.TraktAccounts
import gives.robert.lgtv.trakt.api.TraktLink
import gives.robert.lgtv.trakt.api.TraktSync
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.trakt.api.ScrobbleAction
import gives.robert.lgtv.trakt.api.TraktMedia
import gives.robert.lgtv.trakt.api.TraktWatched
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.map

/**
 * The one Trakt for tests, as both [TraktAccounts] and [TraktSync]: set [links] (none: NotLinked)
 * and [watchedBy]; what was asked is in [started], [cancelled], [unlinked], [scrobbles], [marked].
 */
class FakeTrakt : TraktAccounts, TraktSync {
    val links = MutableStateFlow<Map<AccountKey, TraktLink>>(emptyMap())
    val watchedBy = mutableMapOf<AccountKey, TraktWatched>()
    val started = mutableListOf<AccountKey>()
    val cancelled = mutableListOf<AccountKey>()
    val unlinked = mutableListOf<AccountKey>()
    val scrobbles = mutableListOf<Triple<ScrobbleAction, TraktMedia, Double>>()
    val marked = mutableListOf<Pair<TraktMedia, Boolean>>()

    override fun link(account: AccountKey): Flow<TraktLink> = links.map { all -> all[account] ?: TraktLink.NotLinked }

    override fun startLinking(account: AccountKey) {
        started += account
        links.value += account to TraktLink.Waiting("ABCD1234", "https://trakt.tv/activate")
    }

    override fun cancelLinking(account: AccountKey) {
        cancelled += account
        links.value -= account
    }

    override suspend fun unlink(account: AccountKey) {
        unlinked += account
        links.value -= account
    }

    /** Linked: [links] says so, or [watchedBy] has the account. */
    override suspend fun isLinked(account: AccountKey): Boolean = links.value[account] is TraktLink.Linked || account in watchedBy

    override suspend fun scrobble(account: AccountKey, action: ScrobbleAction, media: TraktMedia, progressPercent: Double) {
        scrobbles += Triple(action, media, progressPercent)
    }

    override suspend fun setWatched(account: AccountKey, media: TraktMedia, watched: Boolean) {
        marked += media to watched
    }

    override suspend fun watched(account: AccountKey): TraktWatched = watchedBy[account] ?: TraktWatched.Nothing
}
