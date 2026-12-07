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
 * The one [ServerStore] for tests: in memory, starting with [servers] and [users]. [touched]
 * records touchUser calls; [lastSession] is the most recently touched user (else none).
 */
class FakeServerStore(servers: List<SavedServer> = emptyList(), users: List<SavedUser> = emptyList()) : ServerStore {
    private val savedServers = MutableStateFlow(servers)
    private val savedUsers = MutableStateFlow(users)
    val touched = mutableListOf<Pair<String, String>>()

    override fun observeServers(): Flow<List<SavedServer>> = savedServers
    override suspend fun servers(): List<SavedServer> = savedServers.value
    override suspend fun server(baseUrl: String): SavedServer? = savedServers.value.firstOrNull { server -> server.baseUrl == baseUrl }
    override suspend fun hasServers(): Boolean = savedServers.value.isNotEmpty()

    override suspend fun saveServer(baseUrl: String, kind: ServerKind, name: String) {
        savedServers.value = savedServers.value.filterNot { server -> server.baseUrl == baseUrl } +
            SavedServer(baseUrl, kind, name, addedAtMillis = 0, lastUsedAtMillis = 0)
    }

    override suspend fun removeServer(baseUrl: String) {
        savedServers.value = savedServers.value.filterNot { server -> server.baseUrl == baseUrl }
        savedUsers.value = savedUsers.value.filterNot { user -> user.baseUrl == baseUrl }
    }

    override fun observeUsers(baseUrl: String): Flow<List<SavedUser>> = savedUsers.map { users -> users.filter { user -> user.baseUrl == baseUrl } }
    override suspend fun users(baseUrl: String): List<SavedUser> = savedUsers.value.filter { user -> user.baseUrl == baseUrl }

    override suspend fun saveUser(baseUrl: String, userId: String, userName: String, imageUrl: String?, accessToken: String) {
        savedUsers.value = savedUsers.value.filterNot { user -> user.baseUrl == baseUrl && user.userId == userId } +
            SavedUser(baseUrl, userId, userName, imageUrl, accessToken, lastUsedAtMillis = 0)
    }

    override suspend fun touchUser(baseUrl: String, userId: String) {
        touched += baseUrl to userId
    }

    override suspend fun removeUser(baseUrl: String, userId: String) {
        savedUsers.value = savedUsers.value.filterNot { user -> user.baseUrl == baseUrl && user.userId == userId }
    }

    override suspend fun lastSession(): SavedSession? {
        val (baseUrl, userId) = touched.lastOrNull() ?: return null
        val server = server(baseUrl) ?: return null
        val user = savedUsers.value.firstOrNull { user -> user.baseUrl == baseUrl && user.userId == userId } ?: return null
        return SavedSession(server, user)
    }
}
