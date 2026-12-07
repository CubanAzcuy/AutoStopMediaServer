package gives.robert.lgtv.storage.impl

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.storage.api.AccountItemStore
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.StoredChoice
import gives.robert.lgtv.storage.api.StoredProgress
import gives.robert.lgtv.storage.db.Account_progress
import gives.robert.lgtv.storage.db.Item_choice
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.time.Clock

/** [AccountItemStore] on the app's SQLite database (AccountItem.sq). */
@ContributesBinding(AppScope::class)
@Inject
class SqlAccountItemStore(
    private val database: LookingGlassDatabase,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val clock: Clock = Clock.System,
) : AccountItemStore {

    private val items get() = database.accountItemQueries

    override suspend fun favorites(account: AccountKey): List<String> = withContext(io) {
        items.selectFavorites(account.baseUrl, account.accountId).executeAsList()
    }

    override suspend fun setFavorite(account: AccountKey, itemId: String, favorite: Boolean) = withContext(io) {
        if (favorite) items.addFavorite(account.baseUrl, account.accountId, itemId, clock.now().toEpochMilliseconds())
        else items.removeFavorite(account.baseUrl, account.accountId, itemId)
        Unit
    }

    override suspend fun choice(account: AccountKey, itemId: String): StoredChoice? = withContext(io) {
        items.selectChoice(account.baseUrl, account.accountId, itemId).executeAsOneOrNull()?.let { row ->
            StoredChoice(row.version_id, row.audio_id, row.audio_language, row.subtitle_id, row.subtitle_language)
        }
    }

    override suspend fun saveChoice(account: AccountKey, itemId: String, choice: StoredChoice) = withContext(io) {
        items.saveChoice(
            Item_choice(
                base_url = account.baseUrl,
                account_id = account.accountId,
                item_id = itemId,
                version_id = choice.versionId,
                audio_id = choice.audioId,
                audio_language = choice.audioLanguage,
                subtitle_id = choice.subtitleId,
                subtitle_language = choice.subtitleLanguage,
                updated_at = clock.now().toEpochMilliseconds(),
            ),
        )
        Unit
    }

    override suspend fun progress(account: AccountKey): Map<String, StoredProgress> = withContext(io) {
        items.selectProgress(account.baseUrl, account.accountId).executeAsList().associate { row -> row.item_id to row.toStored() }
    }

    override suspend fun saveProgress(account: AccountKey, itemId: String, positionMs: Long, played: Boolean) = withContext(io) {
        items.saveProgress(account.baseUrl, account.accountId, itemId, positionMs, if (played) 1L else 0L, clock.now().toEpochMilliseconds())
        Unit
    }

    override suspend fun inProgress(account: AccountKey, limit: Int): List<StoredProgress> = withContext(io) {
        items.selectInProgress(account.baseUrl, account.accountId, limit.toLong()).executeAsList().map { row -> row.toStored() }
    }

    override suspend fun addWatch(account: AccountKey, itemId: String) = withContext(io) {
        items.addWatch(account.baseUrl, account.accountId, itemId)
        Unit
    }

    override suspend fun rewatched(account: AccountKey, limit: Int): List<String> = withContext(io) {
        items.selectRewatched(account.baseUrl, account.accountId, limit.toLong()).executeAsList()
    }

    private fun Account_progress.toStored() = StoredProgress(item_id, position_ms, played == 1L, updated_at, play_count.toInt())
}
