package gives.robert.lgtv.testing

import gives.robert.lgtv.storage.api.AccountLockStore
import gives.robert.lgtv.storage.api.StoredPin
import gives.robert.lgtv.storage.api.StoredSubAccount

/** The one [AccountLockStore] for tests: rows in memory. */
class FakeAccountLockStore : AccountLockStore {
    val pins = mutableMapOf<Pair<String, String>, StoredPin>()
    val accounts = mutableListOf<StoredSubAccount>()

    override suspend fun savePin(baseUrl: String, userId: String, pin: StoredPin) {
        pins[baseUrl to userId] = pin
    }

    override suspend fun pin(baseUrl: String, userId: String): StoredPin? = pins[baseUrl to userId]

    override suspend fun deletePin(baseUrl: String, userId: String) {
        pins.remove(baseUrl to userId)
    }

    override suspend fun subAccounts(baseUrl: String, parentUserId: String): List<StoredSubAccount> =
        accounts.filter { account -> account.baseUrl == baseUrl && account.parentUserId == parentUserId }

    override suspend fun subAccount(id: String): StoredSubAccount? = accounts.firstOrNull { account -> account.id == id }

    override suspend fun insertSubAccount(account: StoredSubAccount) {
        accounts += account
    }

    override suspend fun setMaxAge(id: String, maxAge: Int?) {
        accounts.replaceAll { account -> if (account.id == id) account.copy(maxAge = maxAge) else account }
    }

    override suspend fun setLook(id: String, look: String) {
        accounts.replaceAll { account -> if (account.id == id) account.copy(look = look) else account }
    }

    override suspend fun setTimed(id: String, timed: Boolean) {
        accounts.replaceAll { account -> if (account.id == id) account.copy(timed = timed) else account }
    }

    override suspend fun touchSubAccount(id: String, atMillis: Long) {
        accounts.replaceAll { account -> if (account.id == id) account.copy(lastUsedAtMillis = atMillis) else account }
    }

    override suspend fun deleteSubAccount(id: String) {
        accounts.removeAll { account -> account.id == id }
    }
}
