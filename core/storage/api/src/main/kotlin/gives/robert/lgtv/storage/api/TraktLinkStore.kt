package gives.robert.lgtv.storage.api

import kotlinx.coroutines.flow.Flow

/** An account's Trakt sign-in: who ([username]), its tokens, and when the access token runs out. */
data class StoredTraktLink(
    val username: String,
    val accessToken: String,
    val refreshToken: String,
    val expiresAtMillis: Long,
)

/** Each account's Trakt sign-in on this TV. Rows only; data/trakt decides what they mean. */
interface TraktLinkStore {
    /** [account]'s sign-in, and every change to it; null: not linked. */
    fun link(account: AccountKey): Flow<StoredTraktLink?>

    suspend fun save(account: AccountKey, link: StoredTraktLink)

    suspend fun remove(account: AccountKey)
}
