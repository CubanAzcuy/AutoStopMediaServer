package gives.robert.lgtv.trakt.impl

import android.util.Log
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.trakt.api.TraktAccounts
import gives.robert.lgtv.trakt.api.TraktLink
import gives.robert.lgtv.trakt.api.TraktSync
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.StoredTraktLink
import gives.robert.lgtv.storage.api.TraktLinkStore
import gives.robert.lgtv.trakt.api.ScrobbleAction
import gives.robert.lgtv.trakt.api.TraktMedia
import gives.robert.lgtv.trakt.api.TraktWatched
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlin.time.Clock
import kotlin.time.ComparableTimeMark
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TimeSource

/**
 * [TraktAccounts] and [TraktSync]: each account's Trakt sign-in, kept in [store], its access token
 * refreshed a day before it runs out, and what it has watched asked again every [WATCHED_FOR].
 */
@SingleIn(AppScope::class)
@ContributesBinding(AppScope::class, binding = dev.zacsweers.metro.binding<TraktAccounts>())
@ContributesBinding(AppScope::class, binding = dev.zacsweers.metro.binding<TraktSync>())
@Inject
class DefaultTrakt(
    private val api: TraktApi,
    private val store: TraktLinkStore,
    /** For when a token runs out (saved, so a wall clock). */
    private val clock: Clock = Clock.System,
    /** For how old what's cached is. */
    private val timeSource: TimeSource.WithComparableMarks = TimeSource.Monotonic,
    /** Linking carries on after the panel that started it closes. */
    private val scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.IO),
) : TraktAccounts, TraktSync {

    companion object {
        private const val TAG = "Trakt"

        /** A token this close to running out is refreshed first. */
        private val REFRESH_BEFORE = 1.days

        /** What an account has watched is asked again after this long. */
        private val WATCHED_FOR = 5.minutes
    }

    /** Linking in progress (Starting, Waiting, Failed), by account; none: what's saved says. */
    private val linking = MutableStateFlow<Map<AccountKey, TraktLink>>(emptyMap())
    private val linkJobs = mutableMapOf<AccountKey, Job>()

    private class Cached(val watched: TraktWatched, val at: ComparableTimeMark)

    private val watchedCache = mutableMapOf<AccountKey, Cached>()
    private val tokens = Mutex()

    // ── Linking ────────────────────────────────────────────────────────────────────────────────

    override fun link(account: AccountKey): Flow<TraktLink> = combine(store.link(account), linking) { saved, inProgress ->
        when {
            !api.configured -> TraktLink.Unavailable
            inProgress[account] != null -> inProgress.getValue(account)
            saved != null -> TraktLink.Linked(saved.username)
            else -> TraktLink.NotLinked
        }
    }

    override fun startLinking(account: AccountKey) {
        if (!api.configured) return
        synchronized(linkJobs) {
            linkJobs.remove(account)?.cancel()
            linkJobs[account] = scope.launch { runLinking(account) }
        }
    }

    override fun cancelLinking(account: AccountKey) {
        synchronized(linkJobs) { linkJobs.remove(account)?.cancel() }
        linking.value -= account
    }

    override suspend fun unlink(account: AccountKey) {
        cancelLinking(account)
        store.remove(account)
        synchronized(watchedCache) { watchedCache.remove(account) }
    }

    /** Asks for a code, shows it, and polls until it's entered (or runs out). */
    private suspend fun runLinking(account: AccountKey) {
        linking.value += account to TraktLink.Starting
        try {
            val code = api.startDeviceAuth()
            linking.value += account to TraktLink.Waiting(code.userCode, code.verificationUrl)
            val until = timeSource.markNow() + code.expiresInSeconds.seconds
            var approved: TraktTokens? = null
            while (approved == null) {
                if (until.hasPassedNow()) throw TraktException("The code ran out. Start again.")
                delay(code.intervalSeconds.seconds)
                approved = api.pollDeviceAuth(code)
            }
            save(account, approved, username = api.username(approved.accessToken))
            linking.value -= account
        } catch (failure: TraktException) {
            linking.value += account to TraktLink.Failed(failure.message ?: "Trakt didn't answer")
        }
    }

    // ── Sync ───────────────────────────────────────────────────────────────────────────────────

    override suspend fun isLinked(account: AccountKey): Boolean = api.configured && store.link(account).first() != null

    override suspend fun scrobble(account: AccountKey, action: ScrobbleAction, media: TraktMedia, progressPercent: Double) {
        val token = accessToken(account) ?: return
        quietly("scrobble ${action.path}") { api.scrobble(token, action, media, progressPercent) }
        // Trakt counts a stop at 80% or more as watched.
        if (action == ScrobbleAction.STOP && progressPercent >= 80) remember(account, media, watched = true)
    }

    override suspend fun setWatched(account: AccountKey, media: TraktMedia, watched: Boolean) {
        val token = accessToken(account) ?: return
        quietly("history") { if (watched) api.addToHistory(token, listOf(media)) else api.removeFromHistory(token, listOf(media)) }
        remember(account, media, watched)
    }

    override suspend fun watched(account: AccountKey): TraktWatched {
        synchronized(watchedCache) { watchedCache[account] }?.takeIf { cached -> cached.at.elapsedNow() < WATCHED_FOR }?.let { cached -> return cached.watched }
        val token = accessToken(account) ?: return TraktWatched.Nothing
        val fresh = quietly("watched") { api.watched(token) } ?: return synchronized(watchedCache) { watchedCache[account]?.watched } ?: TraktWatched.Nothing
        synchronized(watchedCache) { watchedCache[account] = Cached(fresh, timeSource.markNow()) }
        return fresh
    }

    /** Changes what's cached as watched, so the app shows it at once (Trakt is asked again later). */
    private fun remember(account: AccountKey, media: TraktMedia, watched: Boolean) = synchronized(watchedCache) {
        watchedCache[account]?.let { cached -> watchedCache[account] = Cached(cached.watched.with(media, watched), cached.at) }
    }

    // ── Tokens ─────────────────────────────────────────────────────────────────────────────────

    /** [account]'s access token, refreshed first when it's about to run out; null: not linked (or the refresh failed). */
    private suspend fun accessToken(account: AccountKey): String? = tokens.withLock {
        val saved = store.link(account).first() ?: return null
        val now = clock.now().toEpochMilliseconds()
        if (saved.expiresAtMillis - now > REFRESH_BEFORE.inWholeMilliseconds) return saved.accessToken
        val refreshed = quietly("refresh") { api.refresh(saved.refreshToken) } ?: return null
        save(account, refreshed, saved.username)
        refreshed.accessToken
    }

    private suspend fun save(account: AccountKey, tokens: TraktTokens, username: String) {
        val expiresAt = clock.now().toEpochMilliseconds() + tokens.expiresInSeconds.seconds.inWholeMilliseconds
        store.save(account, StoredTraktLink(username, tokens.accessToken, tokens.refreshToken, expiresAt))
    }

    /** Runs [call]; Trakt failing is logged and gives null. */
    private inline fun <T> quietly(what: String, call: () -> T): T? = try {
        call()
    } catch (failure: TraktException) {
        Log.w(TAG, "$what failed: ${failure.message}")
        null
    }
}
