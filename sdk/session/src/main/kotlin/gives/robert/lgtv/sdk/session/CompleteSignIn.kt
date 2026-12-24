package gives.robert.lgtv.sdk.session

import dev.zacsweers.metro.Inject
import gives.robert.lgtv.sdk.api.server.ServerInfo
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext

/**
 * The end of every sign-in: what has to be saved, then the session. Once started it finishes, even if
 * the screen is left half way, so nobody is saved without being signed in.
 */
@Inject
class CompleteSignIn(
    private val store: ServerStore,
    private val signInManager: SignInManager,
) {

    /** A saved [user] picked again: their saved token, now the last one used. */
    suspend fun savedUser(server: SavedServer, user: SavedUser) = withContext(NonCancellable) {
        store.touchUser(baseUrl = server.baseUrl, userId = user.userId)
        signInManager.signIn(PrimaryAccountOwner(server, user))
    }

    /** A new sign-in on [server]: remembers the server and, when it says who signed in, the user. */
    suspend fun newSignIn(kind: ServerKind, server: ServerInfo, session: Session) = withContext(NonCancellable) {
        store.saveServer(server.baseUrl, kind, server.name)
        session.user?.let { user -> store.saveUser(server.baseUrl, user.id, user.name, user.imageUrl, session.accessToken) }
        signInManager.signIn(PrimaryAccountOwner(kind, server.name, session))
    }
}
