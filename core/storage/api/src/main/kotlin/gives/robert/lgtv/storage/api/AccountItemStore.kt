package gives.robert.lgtv.storage.api

/** Whose: an account on a server (its user id, or 'sub:<id>' for a sub account). */
data class AccountKey(val baseUrl: String, val accountId: String)

/**
 * What an account last picked for a title: [versionId] (the file: quality), the audio track
 * ([audioId], and its [audioLanguage] for another version), and subtitles ([subtitleId]; null: off).
 */
data class StoredChoice(
    val versionId: String?,
    val audioId: String?,
    val audioLanguage: String?,
    val subtitleId: String?,
    val subtitleLanguage: String?,
)

/**
 * How far an account has watched a title: where it stopped ([positionMs]; 0 when done or not
 * started), whether it's watched, and how many times ([watches]).
 */
data class StoredProgress(val itemId: String, val positionMs: Long, val played: Boolean, val updatedAtMillis: Long, val watches: Int = 0)

/** Each account's favourites, per-title picks and (a sub account's) watch progress, as rows. */
interface AccountItemStore {
    /** Newest first. */
    suspend fun favorites(account: AccountKey): List<String>

    suspend fun setFavorite(account: AccountKey, itemId: String, favorite: Boolean)

    suspend fun choice(account: AccountKey, itemId: String): StoredChoice?

    suspend fun saveChoice(account: AccountKey, itemId: String, choice: StoredChoice)

    /** Everything the account has watched, by item id. */
    suspend fun progress(account: AccountKey): Map<String, StoredProgress>

    suspend fun saveProgress(account: AccountKey, itemId: String, positionMs: Long, played: Boolean)

    /** Started and not finished, most recent first. */
    suspend fun inProgress(account: AccountKey, limit: Int): List<StoredProgress>

    /** One more watch of [itemId] (its progress must be saved first). */
    suspend fun addWatch(account: AccountKey, itemId: String)

    /** Titles watched more than once, most recent first. */
    suspend fun rewatched(account: AccountKey, limit: Int): List<String>
}
