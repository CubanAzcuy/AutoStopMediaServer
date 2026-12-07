package gives.robert.lgtv.testing

import gives.robert.lgtv.storage.api.AccountItemStore
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.StoredChoice
import gives.robert.lgtv.storage.api.StoredProgress

/** The one [AccountItemStore] for tests: in memory. */
class FakeAccountItemStore : AccountItemStore {
    val favorites = mutableMapOf<AccountKey, MutableList<String>>()
    val choices = mutableMapOf<Pair<AccountKey, String>, StoredChoice>()

    override suspend fun favorites(account: AccountKey): List<String> = favorites[account].orEmpty().reversed()

    override suspend fun setFavorite(account: AccountKey, itemId: String, favorite: Boolean) {
        val list = favorites.getOrPut(account) { mutableListOf() }
        list.remove(itemId)
        if (favorite) list += itemId
    }

    override suspend fun choice(account: AccountKey, itemId: String): StoredChoice? = choices[account to itemId]

    override suspend fun saveChoice(account: AccountKey, itemId: String, choice: StoredChoice) {
        choices[account to itemId] = choice
    }

    /** Watch progress per account, by item id; [clock] orders it. */
    val progress = mutableMapOf<AccountKey, MutableMap<String, StoredProgress>>()
    private var clock = 0L

    override suspend fun progress(account: AccountKey): Map<String, StoredProgress> = progress[account].orEmpty()

    override suspend fun saveProgress(account: AccountKey, itemId: String, positionMs: Long, played: Boolean) {
        val saved = progress.getOrPut(account) { mutableMapOf() }
        saved[itemId] = StoredProgress(itemId, positionMs, played, ++clock, saved[itemId]?.watches ?: 0)
    }

    override suspend fun addWatch(account: AccountKey, itemId: String) {
        progress[account]?.get(itemId)?.let { saved -> progress.getValue(account)[itemId] = saved.copy(watches = saved.watches + 1) }
    }

    override suspend fun rewatched(account: AccountKey, limit: Int): List<String> =
        progress[account].orEmpty().values.filter { it.watches >= 2 }.sortedByDescending { it.updatedAtMillis }.map { it.itemId }.take(limit)

    override suspend fun inProgress(account: AccountKey, limit: Int): List<StoredProgress> =
        progress[account].orEmpty().values.filter { !it.played && it.positionMs > 0 }.sortedByDescending { it.updatedAtMillis }.take(limit)
}
