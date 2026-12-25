package gives.robert.lgtv.storage.api

/** A saved PIN: its hash and salt (hex). What they mean is data/account's. */
data class StoredPin(val hash: String, val salt: String)

/**
 * A sub account as saved: under [baseUrl] + [parentUserId], its age limit ([maxAge]; null: all),
 * PIN hash, its [look] ("full", "simple" or "grid") and whether it's [timed] (what they mean is data/account's).
 */
data class StoredSubAccount(
    val id: String,
    val baseUrl: String,
    val parentUserId: String,
    val name: String,
    val maxAge: Int?,
    val pin: StoredPin,
    val createdAtMillis: Long,
    val lastUsedAtMillis: Long,
    val look: String = "simple",
    val timed: Boolean = false,
)

/**
 * PINs and sub accounts, as rows: no hashing and no rules (those are data/account's). Removing a
 * server removes its rows (ServerStore.removeServer).
 */
interface AccountLockStore {
    suspend fun savePin(baseUrl: String, userId: String, pin: StoredPin)

    suspend fun pin(baseUrl: String, userId: String): StoredPin?

    /** [parentUserId]'s sub accounts, oldest first. */
    suspend fun subAccounts(baseUrl: String, parentUserId: String): List<StoredSubAccount>

    suspend fun subAccount(id: String): StoredSubAccount?

    suspend fun insertSubAccount(account: StoredSubAccount)

    suspend fun setMaxAge(id: String, maxAge: Int?)

    suspend fun setLook(id: String, look: String)

    suspend fun setTimed(id: String, timed: Boolean)

    suspend fun touchSubAccount(id: String, atMillis: Long)

    /** Removes the sub account with its favourites, picks, watch progress and Trakt link. */
    suspend fun deleteSubAccount(id: String)
}
