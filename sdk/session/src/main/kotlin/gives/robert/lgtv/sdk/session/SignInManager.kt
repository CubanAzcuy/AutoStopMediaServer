package gives.robert.lgtv.sdk.session

import android.util.Log
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.network.ServerAuth
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.storage.api.AccountLockStore
import gives.robert.lgtv.storage.api.ServerStore
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient

/**
 * Who's signed in: holds the signed-in user's [SessionGraph] (their APIs, cache and screens), or
 * nothing. The only place a SessionGraph is made or dropped. App-wide: one for the whole app.
 *
 * - [signIn] after a sign-in, picking a saved user, or switching user. Always a new graph: the
 *   last user's caches and screens go with theirs.
 * - [signOut] to sign out.
 * - [rejected] when the server rejects the token (401): forgets the saved token, signs out, and
 *   sends the server's address on [kickedOut] so the app shows that server's users.
 *
 * Safe to call from any thread.
 */
interface SignInManager {
    /** The signed-in user's graph, or null when nobody is. AppNavigation shows Main from it. */
    val signedIn: StateFlow<SessionGraph?>

    /** Addresses of servers that rejected the session, in order. AppNavigation goes to their users. */
    val kickedOut: SharedFlow<String>

    /** Why the last session ended, when it says ("Time's up"); cleared by the next sign-in. Accounts shows it. */
    val signOutNotice: StateFlow<String?>

    fun signIn(active: AccountSession)

    /** Ends the session; [notice] says why (shown on Accounts). */
    fun signOut(notice: String? = null)

    suspend fun rejected(active: AccountSession)

    /**
     * Signs the last used saved user back in (their saved token; the server isn't asked, so it
     * works offline). False when nothing is saved, when that user has a PIN (then it's asked
     * for: the app shows the accounts), or when this TV has child profiles (any saved user has a
     * sub account: nobody gets in without a PIN). For starting up, and for a screen restored after the app
     * was stopped in the background (it comes back without a session).
     *
     * Only at the start of the app's run: once a session has started or ended, nobody is signed in
     * on their own (false after a sign-out or a rejected token; true while someone is signed in,
     * who stays).
     */
    suspend fun resumeLastSession(): Boolean
}

@ContributesBinding(AppScope::class)
@SingleIn(AppScope::class)
@Inject
class DefaultSignInManager(
    /** Builds a new SessionGraph (Metro generates it). */
    private val graphFactory: SessionGraph.Factory,
    private val store: ServerStore,
    private val locks: AccountLockStore,
    /** The app's HTTP: its idle connections are closed when the user changes (see [forgetConnections]). */
    private val okHttp: OkHttpClient,
    /** The signed-in server's headers for requests that don't add their own (pictures). */
    private val serverAuth: ServerAuth,
) : SignInManager {

    companion object {
        private const val TAG = "SignInManager"
    }

    private val _signedIn = MutableStateFlow<SessionGraph?>(null)
    override val signedIn: StateFlow<SessionGraph?> = _signedIn.asStateFlow()

    private val _kickedOut = MutableSharedFlow<String>(extraBufferCapacity = 1, onBufferOverflow = BufferOverflow.DROP_OLDEST)
    override val kickedOut: SharedFlow<String> = _kickedOut.asSharedFlow()

    private val _signOutNotice = MutableStateFlow<String?>(null)
    override val signOutNotice: StateFlow<String?> = _signOutNotice.asStateFlow()

    /** Held while the session changes (never across a suspending call). */
    private val lock = Any()

    /** A session has started or ended in this run of the app: nothing is resumed any more. */
    private var hadSession = false

    override fun signIn(active: AccountSession) {
        Log.i(TAG, "signing in to a ${active.kind} server")
        forgetConnections()
        val next = graphFactory.createSessionGraph(active)
        val last = synchronized(lock) { startOver(next, notice = null) }
        serverAuth.signedIn(active.baseUrl, pictureHeaders(active))
        last?.sessionScope?.cancel()
    }

    override fun signOut(notice: String?) {
        Log.i(TAG, "signing out")
        forgetConnections()
        serverAuth.signedOut()
        val last = synchronized(lock) { startOver(null, notice) }
        last?.sessionScope?.cancel()
    }

    override suspend fun resumeLastSession(): Boolean {
        if (synchronized(lock) { hadSession }) return _signedIn.value != null
        val last = runCatching { store.lastSession() }.getOrNull() ?: return false
        if (runCatching { locks.pin(last.server.baseUrl, last.user.userId) != null }.getOrDefault(true)) return false
        if (hasChildProfiles()) return false
        val owner = PrimaryAccountOwner(last.server, last.user)
        forgetConnections()
        val next = graphFactory.createSessionGraph(owner)
        // Someone may have signed in or out while the saved session was being read: theirs stands.
        val resumed = synchronized(lock) {
            val nobodyYet = !hadSession
            if (nobodyYet) startOver(next, notice = null)
            nobodyYet
        }
        if (resumed) serverAuth.signedIn(owner.baseUrl, pictureHeaders(owner))
        return _signedIn.value != null
    }

    override suspend fun rejected(active: AccountSession) {
        // Only if it's still the signed-in session: a late 401 from a user we've switched away from is ignored.
        val turnedDown = _signedIn.value?.takeIf { graph -> graph.active == active } ?: return
        Log.w(TAG, "the ${active.kind} server turned the session down (401): signing out")
        // The call that was rejected may be cancelled with its screen: finish all the same.
        withContext(NonCancellable) {
            active.user?.let { user -> store.removeUser(active.baseUrl, user.id) }
        }
        forgetConnections()
        // Several calls can be rejected at once: only the first ends the session and says so.
        val ended = synchronized(lock) {
            val stillSignedIn = _signedIn.value === turnedDown
            if (stillSignedIn) startOver(null, notice = null)
            stillSignedIn
        }
        if (!ended) return
        serverAuth.signedOut()
        turnedDown.sessionScope.cancel()
        _kickedOut.tryEmit(active.baseUrl)
    }

    /** Whether any saved user on any saved server has a sub account; true too when that can't be read. */
    private suspend fun hasChildProfiles(): Boolean = runCatching {
        store.servers().any { server ->
            store.users(server.baseUrl).any { user -> locks.subAccounts(server.baseUrl, user.userId).isNotEmpty() }
        }
    }.getOrDefault(true)

    /**
     * [next] is the session now, with [notice] saying why the last one ended. Returns the last
     * one: the caller stops what it had running (its clock, its watchers). Call holding [lock].
     */
    private fun startOver(next: SessionGraph?, notice: String?): SessionGraph? {
        val last = _signedIn.value
        hadSession = true
        _signOutNotice.value = notice
        _signedIn.value = next
        return last
    }

    /**
     * Closes the idle connections the last user's requests left open, so nothing of theirs (an
     * HTTP/2 connection to their server) is reused for the next. New ones open as needed.
     */
    private fun forgetConnections() {
        okHttp.connectionPool.evictAll()
    }

    /** Jellyfin's pictures are public; Plex's need the token, sent as a header and never in the URL. */
    private fun pictureHeaders(active: AccountSession): Map<String, String> = when (active.kind) {
        ServerKind.PLEX -> mapOf("X-Plex-Token" to active.session.accessToken)
        ServerKind.JELLYFIN -> emptyMap()
    }
}
