package gives.robert.lgtv.trakt.impl

import android.util.Log
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.coroutines.AppCoroutineScope
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.StoredTraktLink
import gives.robert.lgtv.storage.api.TraktLinkStore
import gives.robert.lgtv.trakt.api.ScrobbleAction
import gives.robert.lgtv.trakt.api.TraktAccounts
import gives.robert.lgtv.trakt.api.TraktLink
import gives.robert.lgtv.trakt.api.TraktMedia
import gives.robert.lgtv.trakt.api.TraktSync
import gives.robert.lgtv.trakt.api.TraktWatched
import kotlin.time.Clock
import kotlin.time.ComparableTimeMark
import kotlin.time.Duration.Companion.hours
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TimeSource
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull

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
    @AppCoroutineScope private val scope: CoroutineScope,
) : TraktAccounts, TraktSync {

    companion object {
        private const val TAG = "Trakt"

        /** A token this close to running out is refreshed first. They last a day: much less than that, or every call would refresh. */
        private val REFRESH_BEFORE = 1.hours

        /** What an account has watched is asked again after this long. */
        private val WATCHED_FOR = 5.minutes

        /** Trakt didn't answer: not asked again before this. */
        private val RETRY_AFTER = 1.minutes

        /** The longest a screen waits for what was watched the first time; it carries on in the background. */
        private val LONGEST_WAIT = 1.seconds

        /** Added to the time between device-code polls each time Trakt says to slow down. */
        private val SLOW_DOWN_STEP = 5.seconds
    }

    /** Linking in progress (Starting, Waiting, Failed), by account; none: what's saved says. */
    private val linking = MutableStateFlow<Map<AccountKey, TraktLink>>(emptyMap())
    private val linkJobs = mutableMapOf<AccountKey, Job>()

    /** What Trakt said, asked again after [until]. */
    private class Cached(val watched: TraktWatched, val until: ComparableTimeMark)

    private val watchedCache = mutableMapOf<AccountKey, Cached>()
    /** Being asked now, by account: everyone who needs it waits for the same answer. Guarded by [watchedCache]. */
    private val watchedLoads = mutableMapOf<AccountKey, Deferred<TraktWatched>>()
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
            val job = scope.launch(start = CoroutineStart.LAZY) { runLinking(account) }
            linkJobs[account] = job
            // Finished: forgotten, unless another has taken its place.
            job.invokeOnCompletion { synchronized(linkJobs) { if (linkJobs[account] === job) linkJobs.remove(account) } }
            job.start()
        }
    }

    override fun cancelLinking(account: AccountKey) {
        synchronized(linkJobs) { linkJobs.remove(account)?.cancel() }
        linking.update { inProgress -> inProgress - account }
    }

    override suspend fun unlink(account: AccountKey) {
        cancelLinking(account)
        // Stopped first, or it could save a new token after this one is gone.
        synchronized(watchedCache) { watchedLoads.remove(account) }?.cancelAndJoin()
        store.remove(account)
        synchronized(watchedCache) { watchedCache.remove(account) }
    }

    /** Asks for a code, shows it, and polls until it's entered (or runs out). */
    private suspend fun runLinking(account: AccountKey) {
        linking.update { inProgress -> inProgress + (account to TraktLink.Starting) }
        try {
            val code = api.startDeviceAuth()
            linking.update { inProgress -> inProgress + (account to TraktLink.Waiting(code.userCode, code.verificationUrl)) }
            val until = timeSource.markNow() + code.expiresInSeconds.seconds
            var interval = code.intervalSeconds.seconds
            var approved: TraktTokens? = null
            while (approved == null) {
                if (until.hasPassedNow()) throw TraktException("The code ran out. Start again.")
                delay(interval)
                try {
                    approved = api.pollDeviceAuth(code)
                } catch (_: TraktSlowDownException) {
                    interval += SLOW_DOWN_STEP
                }
            }
            save(account, approved, username = api.username(approved.accessToken))
            linking.update { inProgress -> inProgress - account }
        } catch (failure: TraktException) {
            linking.update { inProgress -> inProgress + (account to TraktLink.Failed(failure.message ?: "Trakt didn't answer")) }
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

    /**
     * Every list and page asks this first, so it hardly waits: what was heard last, even when it's
     * old (a new answer is asked for in the background), else [LONGEST_WAIT] at most.
     */
    override suspend fun watched(account: AccountKey): TraktWatched {
        val load = synchronized(watchedCache) {
            val cached = watchedCache[account]
            if (cached != null && !cached.until.hasPassedNow()) return cached.watched
            val asking = watchedLoads[account]?.takeIf { load -> load.isActive } ?: scope.async { askWatched(account) }.also { load -> watchedLoads[account] = load }
            if (cached != null) return cached.watched
            asking
        }
        return withTimeoutOrNull(LONGEST_WAIT) { load.await() } ?: TraktWatched.Nothing
    }

    /** Asks Trakt and keeps the answer; when it fails, what was known, for [RETRY_AFTER]. Not linked: nothing is kept. */
    private suspend fun askWatched(account: AccountKey): TraktWatched {
        if (!isLinked(account)) return TraktWatched.Nothing
        val token = accessToken(account)
        // The token turned out to be revoked: not linked any more, so nothing is kept.
        if (token == null && !isLinked(account)) return TraktWatched.Nothing
        val fresh = token?.let { quietly("watched") { api.watched(token) } }
        currentCoroutineContext().ensureActive()
        return synchronized(watchedCache) {
            val watched = fresh ?: watchedCache[account]?.watched ?: TraktWatched.Nothing
            watchedCache[account] = Cached(watched, until = timeSource.markNow() + if (fresh != null) WATCHED_FOR else RETRY_AFTER)
            watched
        }
    }

    /** Changes what's cached as watched, so the app shows it at once (Trakt is asked again later). */
    private fun remember(account: AccountKey, media: TraktMedia, watched: Boolean) = synchronized(watchedCache) {
        watchedCache[account]?.let { cached -> watchedCache[account] = Cached(cached.watched.with(media, watched), cached.until) }
    }

    // ── Tokens ─────────────────────────────────────────────────────────────────────────────────

    /**
     * [account]'s access token, refreshed first when it's about to run out; null: not linked, or run out and the refresh failed.
     * A refresh Trakt refuses for good (access revoked) unlinks the account.
     */
    private suspend fun accessToken(account: AccountKey): String? = tokens.withLock {
        val saved = store.link(account).first() ?: return null
        val now = clock.now().toEpochMilliseconds()
        if (saved.expiresAtMillis - now > REFRESH_BEFORE.inWholeMilliseconds) return saved.accessToken
        val refreshed = try {
            quietly("refresh") { api.refresh(saved.refreshToken) } ?: return saved.accessToken.takeIf { saved.expiresAtMillis > now }
        } catch (_: TraktRevokedException) {
            forgetRevoked(account, saved.refreshToken)
            return null
        }
        save(account, refreshed, saved.username)
        refreshed.accessToken
    }

    /** Removes the sign-in whose [refreshToken] was refused, unless the account has been linked again since. */
    private suspend fun forgetRevoked(account: AccountKey, refreshToken: String) {
        Log.w(TAG, "access was revoked: unlinking")
        if (store.link(account).first()?.refreshToken != refreshToken) return
        store.remove(account)
        synchronized(watchedCache) { watchedCache.remove(account) }
    }

    private suspend fun save(account: AccountKey, tokens: TraktTokens, username: String) {
        val expiresAt = clock.now().toEpochMilliseconds() + tokens.expiresInSeconds.seconds.inWholeMilliseconds
        store.save(account, StoredTraktLink(username, tokens.accessToken, tokens.refreshToken, expiresAt))
    }

    /** Runs [call]; Trakt failing is logged and gives null. */
    private inline fun <T> quietly(what: String, call: () -> T): T? = try {
        call()
    } catch (revoked: TraktRevokedException) {
        // Not a passing fault: whoever asked unlinks.
        throw revoked
    } catch (failure: TraktException) {
        Log.w(TAG, "$what failed: ${failure.message}")
        null
    }
}
