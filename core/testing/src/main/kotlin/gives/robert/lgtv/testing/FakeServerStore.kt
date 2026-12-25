package gives.robert.lgtv.testing

import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedSession
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.map

/**
 * The one [ServerStore] for tests: in memory, starting with [servers] and [users], and ordered,
 * kept and refused as the database does it. [touched] records touchUser calls.
 */
class FakeServerStore(servers: List<SavedServer> = emptyList(), users: List<SavedUser> = emptyList()) : ServerStore {
    private val savedServers = MutableStateFlow(servers)
    private val savedUsers = MutableStateFlow(users)
    val touched = mutableListOf<Pair<String, String>>()

    /** "Now" for what's saved: later with every save. */
    private var now = (servers.map { server -> server.lastUsedAtMillis } + users.map { user -> user.lastUsedAtMillis }).maxOrNull() ?: 0L

    override fun observeServers(): Flow<List<SavedServer>> = savedServers.map { saved -> saved.lastUsedFirst() }
    override suspend fun servers(): List<SavedServer> = savedServers.value.lastUsedFirst()
    override suspend fun server(baseUrl: String): SavedServer? = savedServers.value.firstOrNull { server -> server.baseUrl == baseUrl }
    override suspend fun hasServers(): Boolean = savedServers.value.isNotEmpty()

    override suspend fun saveServer(baseUrl: String, kind: ServerKind, name: String) {
        val time = ++now
        val addedAt = server(baseUrl)?.addedAtMillis ?: time
        savedServers.value = savedServers.value.filterNot { server -> server.baseUrl == baseUrl } +
            SavedServer(baseUrl, kind, name, addedAtMillis = addedAt, lastUsedAtMillis = time)
    }

    override suspend fun removeServer(baseUrl: String) {
        savedServers.value = savedServers.value.filterNot { server -> server.baseUrl == baseUrl }
        savedUsers.value = savedUsers.value.filterNot { user -> user.baseUrl == baseUrl }
    }

    override fun observeUsers(baseUrl: String): Flow<List<SavedUser>> = savedUsers.map { users -> users.on(baseUrl) }
    override suspend fun users(baseUrl: String): List<SavedUser> = savedUsers.value.on(baseUrl)

    override suspend fun saveUser(baseUrl: String, userId: String, userName: String, imageUrl: String?, accessToken: String) {
        check(server(baseUrl) != null) { "no saved server $baseUrl" }
        val time = ++now
        savedUsers.value = savedUsers.value.filterNot { user -> user.baseUrl == baseUrl && user.userId == userId } +
            SavedUser(baseUrl, userId, userName, imageUrl, accessToken, lastUsedAtMillis = time)
        useServer(baseUrl, time)
    }

    override suspend fun touchUser(baseUrl: String, userId: String) {
        touched += baseUrl to userId
        val time = ++now
        savedUsers.value = savedUsers.value.map { user ->
            if (user.baseUrl == baseUrl && user.userId == userId) user.copy(lastUsedAtMillis = time) else user
        }
        useServer(baseUrl, time)
    }

    override suspend fun removeUser(baseUrl: String, userId: String) {
        savedUsers.value = savedUsers.value.filterNot { user -> user.baseUrl == baseUrl && user.userId == userId }
    }

    override suspend fun lastSession(): SavedSession? {
        val user = savedUsers.value.maxByOrNull { user -> user.lastUsedAtMillis } ?: return null
        val server = server(user.baseUrl) ?: return null
        return SavedSession(server, user)
    }

    private fun useServer(baseUrl: String, time: Long) {
        savedServers.value = savedServers.value.map { server -> if (server.baseUrl == baseUrl) server.copy(lastUsedAtMillis = time) else server }
    }

    private fun List<SavedServer>.lastUsedFirst() = sortedByDescending { server -> server.lastUsedAtMillis }

    private fun List<SavedUser>.on(baseUrl: String) =
        filter { user -> user.baseUrl == baseUrl }.sortedByDescending { user -> user.lastUsedAtMillis }
}
