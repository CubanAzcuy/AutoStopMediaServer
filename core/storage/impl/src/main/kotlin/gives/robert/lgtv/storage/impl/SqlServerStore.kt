package gives.robert.lgtv.storage.impl

import app.cash.sqldelight.coroutines.asFlow
import app.cash.sqldelight.coroutines.mapToList
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedSession
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import gives.robert.lgtv.storage.db.Saved_server
import gives.robert.lgtv.storage.db.Saved_users
import gives.robert.lgtv.storage.db.SelectLastSession
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withContext
import kotlin.time.Clock

/** [ServerStore] on the app's SQLite database (SQLDelight). */
@ContributesBinding(AppScope::class)
@Inject
class SqlServerStore(
    private val database: LookingGlassDatabase,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val clock: Clock = Clock.System,
) : ServerStore {

    private val servers get() = database.savedServerQueries
    private val users get() = database.savedUserQueries

    override fun observeServers(): Flow<List<SavedServer>> =
        servers.selectAll().asFlow().mapToList(io).mapRows { it.toSavedServer() }

    override suspend fun servers(): List<SavedServer> = withContext(io) {
        servers.selectAll().executeAsList().map { it.toSavedServer() }
    }

    override suspend fun server(baseUrl: String): SavedServer? = withContext(io) {
        servers.selectByUrl(baseUrl).executeAsOneOrNull()?.toSavedServer()
    }

    override suspend fun hasServers(): Boolean = withContext(io) { servers.count().executeAsOne() > 0 }

    override suspend fun saveServer(baseUrl: String, kind: ServerKind, name: String) = withContext(io) {
        servers.upsert(kind = kind, name = name, now = clock.now().toEpochMilliseconds(), base_url = baseUrl)
        Unit
    }

    /**
     * Removes the server and everything saved under its address: its users and their libraries
     * (cascade), their PINs and sub accounts, every account's favourites, picks, progress and Trakt
     * link, the hand-set ages, Common Sense links and candidates, and ending reports. (The reviews
     * themselves are shared between servers and stay.) Removing one user keeps all but their
     * library: a rejected token removes the user, and signing in again should find the rest.
     */
    override suspend fun removeServer(baseUrl: String) = withContext(io) {
        database.transaction {
            servers.delete(baseUrl)
            database.accountLockQueries.deleteSubAccountsOnServer(baseUrl)
            database.accountLockQueries.deletePinsOnServer(baseUrl)
            database.accountItemQueries.deleteFavoritesOnServer(baseUrl)
            database.accountItemQueries.deleteChoicesOnServer(baseUrl)
            database.accountItemQueries.deleteProgressOnServer(baseUrl)
            database.traktLinkQueries.deleteLinksOnServer(baseUrl)
            database.libraryItemQueries.deleteOwnAgesOnServer(baseUrl)
            database.commonSenseQueries.deleteTitleLinksOnServer(baseUrl)
            database.commonSenseQueries.clearCandidates(baseUrl)
            database.endingReportQueries.deleteReportsOnServer(baseUrl)
        }
    }

    override fun observeUsers(baseUrl: String): Flow<List<SavedUser>> =
        users.selectForServer(baseUrl).asFlow().mapToList(io).mapRows { it.toSavedUser() }

    override suspend fun users(baseUrl: String): List<SavedUser> = withContext(io) {
        users.selectForServer(baseUrl).executeAsList().map { it.toSavedUser() }
    }

    override suspend fun saveUser(baseUrl: String, userId: String, userName: String, imageUrl: String?, accessToken: String) =
        withContext(io) {
            val now = clock.now().toEpochMilliseconds()
            database.transaction {
                users.upsert(
                    user_name = userName,
                    user_image_url = imageUrl,
                    access_token = accessToken,
                    last_used_at = now,
                    base_url = baseUrl,
                    user_id = userId,
                )
                servers.touch(now, baseUrl)
            }
        }

    override suspend fun touchUser(baseUrl: String, userId: String) = withContext(io) {
        val now = clock.now().toEpochMilliseconds()
        database.transaction {
            users.touch(now, baseUrl, userId)
            servers.touch(now, baseUrl)
        }
    }

    override suspend fun removeUser(baseUrl: String, userId: String) = withContext(io) {
        users.delete(baseUrl, userId)
        Unit
    }

    override suspend fun lastSession(): SavedSession? = withContext(io) {
        users.selectLastSession().executeAsOneOrNull()?.toSavedSession()
    }

    private fun Saved_server.toSavedServer() = SavedServer(
        baseUrl = base_url,
        kind = kind,
        name = name,
        addedAtMillis = added_at,
        lastUsedAtMillis = last_used_at,
    )

    private fun Saved_users.toSavedUser() = SavedUser(
        baseUrl = base_url,
        userId = user_id,
        userName = user_name,
        imageUrl = user_image_url,
        accessToken = access_token,
        lastUsedAtMillis = last_used_at,
    )

    private fun SelectLastSession.toSavedSession() = SavedSession(
        server = SavedServer(
            baseUrl = base_url,
            kind = kind,
            name = name,
            addedAtMillis = 0, // not selected; not needed to resume
            lastUsedAtMillis = last_used_at,
        ),
        user = SavedUser(base_url, user_id, user_name, user_image_url, access_token, last_used_at),
    )
}

private fun <T, R> Flow<List<T>>.mapRows(transform: (T) -> R): Flow<List<R>> =
    map { rows -> rows.map(transform) }
