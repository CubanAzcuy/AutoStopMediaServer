package gives.robert.lgtv.storage.impl

import app.cash.sqldelight.coroutines.asFlow
import app.cash.sqldelight.coroutines.mapToOneOrNull
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.StoredTraktLink
import gives.robert.lgtv.storage.api.TraktLinkStore
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.withContext

/** [TraktLinkStore] on the app's SQLite database (TraktLink.sq). */
@ContributesBinding(AppScope::class)
@Inject
class SqlTraktLinkStore(private val database: LookingGlassDatabase) : TraktLinkStore {

    override fun link(account: AccountKey): Flow<StoredTraktLink?> =
        database.traktLinkQueries.selectLink(account.baseUrl, account.accountId) { username, accessToken, refreshToken, expiresAt ->
            StoredTraktLink(username, accessToken, refreshToken, expiresAt)
        }.asFlow().mapToOneOrNull(Dispatchers.IO)

    override suspend fun save(account: AccountKey, link: StoredTraktLink) {
        withContext(Dispatchers.IO) {
            database.traktLinkQueries.saveLink(account.baseUrl, account.accountId, link.username, link.accessToken, link.refreshToken, link.expiresAtMillis)
        }
    }

    override suspend fun remove(account: AccountKey) {
        withContext(Dispatchers.IO) { database.traktLinkQueries.removeLink(account.baseUrl, account.accountId) }
    }
}
