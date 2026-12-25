package gives.robert.lgtv.storage.api

import gives.robert.lgtv.sdk.api.server.ServerKind
import kotlinx.coroutines.flow.Flow

/** A server the user added. */
data class SavedServer(
    val baseUrl: String,
    val kind: ServerKind,
    val name: String,
    val addedAtMillis: Long,
    val lastUsedAtMillis: Long,
)

/** A user signed in on [baseUrl]. [accessToken] is that user's session. */
data class SavedUser(
    val baseUrl: String,
    val userId: String,
    val userName: String,
    /** Avatar URL, ready to load; null if they haven't set one. */
    val imageUrl: String?,
    val accessToken: String,
    val lastUsedAtMillis: Long,
)

/** The last sign-in on any server, with what's needed to resume it. */
data class SavedSession(val server: SavedServer, val user: SavedUser)

/**
 * Saved servers and their signed-in users. Every call runs off the main thread; the `observe`
 * flows re-emit whenever their table changes, so a screen showing them stays current.
 */
interface ServerStore {
    // --- servers ---

    /** Every saved server, most recently used first. */
    fun observeServers(): Flow<List<SavedServer>>

    suspend fun servers(): List<SavedServer>

    suspend fun server(baseUrl: String): SavedServer?

    suspend fun hasServers(): Boolean

    /** Adds the server, or updates its kind/name if it's already saved. Its users are kept. */
    suspend fun saveServer(baseUrl: String, kind: ServerKind, name: String)

    /** Removes the server, every user signed in on it and everything saved for it. */
    suspend fun removeServer(baseUrl: String)

    // --- users ---

    /** The users signed in on [baseUrl], most recently used first. */
    fun observeUsers(baseUrl: String): Flow<List<SavedUser>>

    suspend fun users(baseUrl: String): List<SavedUser>

    /**
     * Stores a sign-in (new user, or a new token for one already saved) and marks both the user
     * and its server as just used. The server must already be saved ([saveServer]).
     */
    suspend fun saveUser(baseUrl: String, userId: String, userName: String, imageUrl: String?, accessToken: String)

    /** Marks a saved user (and its server) as just used, e.g. when switching to them. */
    suspend fun touchUser(baseUrl: String, userId: String)

    /** Signs a user out: forgets their token and their saved library (PINs, sub accounts and the rest stay). */
    suspend fun removeUser(baseUrl: String, userId: String)

    /** The most recent sign-in on any server, or null if nobody is signed in. */
    suspend fun lastSession(): SavedSession?
}
