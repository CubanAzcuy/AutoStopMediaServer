package gives.robert.lgtv.storage.impl

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.storage.api.AccountLockStore
import gives.robert.lgtv.storage.api.StoredPin
import gives.robert.lgtv.storage.api.StoredSubAccount
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import gives.robert.lgtv.storage.db.Sub_account
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.time.Clock

/** [AccountLockStore] on the app's SQLite database (AccountLock.sq). */
@ContributesBinding(AppScope::class)
@Inject
class SqlAccountLockStore(
    private val database: LookingGlassDatabase,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val clock: Clock = Clock.System,
) : AccountLockStore {

    companion object {
        /** A sub account's id in [gives.robert.lgtv.storage.api.AccountKey]: 'sub:<id>'. */
        private const val SUB_ACCOUNT_PREFIX = "sub:"
    }

    private val locks get() = database.accountLockQueries

    override suspend fun savePin(baseUrl: String, userId: String, pin: StoredPin) = withContext(io) {
        locks.setPin(baseUrl, userId, pin.hash, pin.salt, clock.now().toEpochMilliseconds())
        Unit
    }

    override suspend fun pin(baseUrl: String, userId: String): StoredPin? = withContext(io) {
        locks.selectPin(baseUrl, userId).executeAsOneOrNull()?.let { row -> StoredPin(row.pin_hash, row.pin_salt) }
    }

    override suspend fun subAccounts(baseUrl: String, parentUserId: String): List<StoredSubAccount> = withContext(io) {
        locks.selectSubAccounts(baseUrl, parentUserId).executeAsList().map { row -> row.toStored() }
    }

    override suspend fun subAccount(id: String): StoredSubAccount? = withContext(io) {
        locks.selectSubAccount(id).executeAsOneOrNull()?.toStored()
    }

    override suspend fun insertSubAccount(account: StoredSubAccount) = withContext(io) {
        locks.insertSubAccount(
            Sub_account(
                id = account.id,
                base_url = account.baseUrl,
                parent_user_id = account.parentUserId,
                name = account.name,
                max_age = account.maxAge?.toLong(),
                pin_hash = account.pin.hash,
                pin_salt = account.pin.salt,
                created_at = account.createdAtMillis,
                last_used_at = account.lastUsedAtMillis,
                mode = account.look,
                timed = if (account.timed) 1 else 0,
            ),
        )
        Unit
    }

    override suspend fun setMaxAge(id: String, maxAge: Int?) = withContext(io) {
        locks.setMaxAge(maxAge?.toLong(), id)
        Unit
    }

    override suspend fun setLook(id: String, look: String) = withContext(io) {
        locks.setLook(look, id)
        Unit
    }

    override suspend fun setTimed(id: String, timed: Boolean) = withContext(io) {
        locks.setTimed(if (timed) 1 else 0, id)
        Unit
    }

    override suspend fun touchSubAccount(id: String, atMillis: Long) = withContext(io) {
        locks.touchSubAccount(atMillis, id)
        Unit
    }

    override suspend fun deleteSubAccount(id: String) = withContext(io) {
        database.transaction {
            locks.selectSubAccount(id).executeAsOneOrNull()?.let { account ->
                val accountId = SUB_ACCOUNT_PREFIX + id
                database.accountItemQueries.deleteFavoritesOfAccount(account.base_url, accountId)
                database.accountItemQueries.deleteChoicesOfAccount(account.base_url, accountId)
                database.accountItemQueries.deleteProgressOfAccount(account.base_url, accountId)
                database.traktLinkQueries.removeLink(account.base_url, accountId)
            }
            locks.deleteSubAccount(id)
        }
    }

    private fun Sub_account.toStored() = StoredSubAccount(
        id = id,
        baseUrl = base_url,
        parentUserId = parent_user_id,
        name = name,
        maxAge = max_age?.toInt(),
        pin = StoredPin(pin_hash, pin_salt),
        createdAtMillis = created_at,
        lastUsedAtMillis = last_used_at,
        look = mode,
        timed = timed != 0L,
    )
}
